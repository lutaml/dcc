# frozen_string_literal: true

require "bigdecimal"
require "bigdecimal/math"

module Dcc
  # `Dcc::QuantityMath` provides BigDecimal-based arithmetic on D-SI
  # quantities with proper uncertainty propagation.
  #
  # `Real` is scalar: RSS (root-sum-square) for addition and subtraction,
  # fractional for multiplication and division. `Matrix` is multivariate and
  # carries a full covariance matrix, propagating by `C_y = J C J^T`.
  # `Complex` is a Cartesian complex quantity built on a two-element
  # `Matrix`, so the correlation between its real and imaginary parts
  # survives every operation.
  module QuantityMath
    # Significant digits requested when taking the square root of a
    # BigDecimal variance. Well past double precision; metrology
    # uncertainties never carry this many digits. Ordinary arithmetic
    # follows the caller's ambient BigDecimal context.
    SQRT_PRECISION = 30

    # Significant digits kept when a unit conversion factor has no finite
    # decimal form (`\minute` into `\hour` is 1/60). A factor with a finite
    # decimal form (`\kilo\ohm` into `\ohm` is 1000) converts exactly.
    CONVERSION_PRECISION = 30

    # Raised when `+` or `-` meets two units that cannot be converted into
    # each other: different dimensions, a unit the resolver cannot ground,
    # or a scale with no plain ratio conversion (`\degreeCelsius`).
    class UnitMismatchError < ::ArgumentError
      attr_reader :left_unit, :right_unit

      def initialize(left_unit, right_unit, detail = nil)
        @left_unit = left_unit
        @right_unit = right_unit
        message = "unit mismatch: #{left_unit.inspect} vs #{right_unit.inspect}"
        super(detail ? "#{message} (#{detail})" : message)
      end
    end

    # Raised when `*`, `/` or `**` meets a unit on an interval or logarithmic
    # scale (`\degreeCelsius`), where a product has no meaning. Units the
    # resolver cannot ground, and declared non-SI units, are not gated.
    class ScaleError < ::ArgumentError
      attr_reader :unit, :scale

      def initialize(unit, scale)
        @unit = unit
        @scale = scale
        super("scale error: #{unit.inspect} is on a " \
              "#{scale || 'mixed'} scale; multiplication, division and " \
              "powers need a ratio scale")
      end
    end

    autoload :Quantity, "dcc/quantity_math/quantity"
    autoload :Real, "dcc/quantity_math/real"
    autoload :Matrix, "dcc/quantity_math/matrix"
    autoload :Complex, "dcc/quantity_math/complex"

    # BigDecimal times an exact Rational unit factor, without rounding when
    # the product has a finite decimal form; otherwise rounded to
    # CONVERSION_PRECISION significant digits. NaN and Infinity have no
    # Rational form, so they pass through (sign flipped for a negative
    # factor), as they do through a same-unit sum.
    #
    # @param decimal [BigDecimal]
    # @param factor [Rational, Integer]
    # @return [BigDecimal]
    def self.scale_decimal(decimal, factor)
      return factor.negative? ? -decimal : decimal unless decimal.finite?

      product = decimal.to_r * factor
      digits = terminating_digits(product.denominator)
      return BigDecimal(product, CONVERSION_PRECISION) unless digits

      scaled = product.numerator * ((10**digits) / product.denominator)
      BigDecimal("#{scaled}e-#{digits}")
    end

    # The k for which `denominator` divides 10**k, or nil if none does.
    def self.terminating_digits(denominator)
      rest, twos = strip_factor(denominator, 2)
      rest, fives = strip_factor(rest, 5)
      rest == 1 ? [twos, fives].max : nil
    end

    # `[n / prime**k, k]` for the largest k with prime**k dividing n.
    def self.strip_factor(number, prime)
      count = 0
      while (number % prime).zero?
        number /= prime
        count += 1
      end
      [number, count]
    end
    private_class_method :terminating_digits, :strip_factor

    # Runs `block` with an unlimited BigDecimal precision, restoring the
    # caller's `BigDecimal.limit` on the way out (including when the block
    # raises). Everything feeding a covariance matrix goes through here: a
    # rounded result is no longer exactly symmetric, and `Matrix`'s
    # validation would reject our own output.
    #
    # @return [Object] whatever `block` returns
    def self.exact_covariance
      BigDecimal.save_limit do
        BigDecimal.limit(0)
        yield
      end
    end
  end
end
