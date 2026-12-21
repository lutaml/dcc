# frozen_string_literal: true

require "bigdecimal"

module Dcc
  module QuantityMath
    # A simple `(value, unit, uncertainty)` value object used by
    # `Dcc::QuantityMath::Real` for arithmetic. Immutable.
    #
    # `unit` stays the siunitx String as written. `resolved_unit` grounds it
    # in unitsdb through `Dcc::Si::UnitResolver` on first use, so the
    # optional unitsml gem is only needed when two different unit strings
    # meet.
    class Quantity
      RATIO_SCALE = "continuous_ratio"

      attr_reader :value, :unit, :uncertainty

      # @param value [BigDecimal, Numeric]
      # @param unit [String, nil] siunitx expression
      # @param uncertainty [BigDecimal, Numeric, nil] 1σ absolute uncertainty
      def initialize(value:, unit: nil, uncertainty: nil)
        @value = cast_decimal(value)
        @unit = unit
        @uncertainty = uncertainty.nil? ? nil : cast_decimal(uncertainty)
      end

      # @return [Boolean] whether the quantity carries uncertainty info.
      def uncertain?
        !uncertainty.nil?
      end

      # The unit grounded in unitsdb, resolved once.
      #
      # @return [Dcc::Si::ResolvedUnit, Dcc::Si::Refusal,
      #   Dcc::Si::DeclaredNonSi, nil] nil when the quantity has no unit
      # @raise [Dcc::MissingDependencyError] when unitsml is not installed
      def resolved_unit
        return @resolved_unit if defined?(@resolved_unit)

        @resolved_unit = unit && ::Dcc::Si::UnitResolver.resolve(unit)
      end

      # @return [Boolean] whether the units are the same string (or both
      #   nil), or resolve to the same SI dimension.
      def same_unit?(other)
        return true if unit == other.unit
        return false if unit.nil? || other.unit.nil?

        mine = resolved_unit
        theirs = other.resolved_unit
        mine.resolved? && theirs.resolved? &&
          mine.dimension == theirs.dimension
      end

      # Exact factor that turns a value in `other`'s unit into a value in
      # this quantity's unit.
      #
      # @return [Rational]
      # @raise [UnitMismatchError] when the units cannot be converted
      def conversion_factor_from(other)
        return Rational(1) if unit == other.unit

        ensure_convertible!(other)
        other.resolved_unit.factor / resolved_unit.factor
      end

      # `other` expressed in this quantity's unit; the uncertainty is scaled
      # by the same factor.
      #
      # @return [Quantity] same class as `other`
      # @raise [UnitMismatchError] when the units cannot be converted
      def convert_operand(other)
        factor = conversion_factor_from(other)
        return other if factor == 1

        sigma = other.uncertainty
        other.class.new(
          value: scale_decimal(other.value, factor),
          unit: unit,
          uncertainty: sigma && scale_decimal(sigma, factor.abs),
        )
      end

      def to_s
        u = uncertain? ? " ± #{uncertainty}" : ""
        n = unit ? " #{unit}" : ""
        "#{value}#{u}#{n}"
      end

      private

      def cast_decimal(value)
        return value if value.is_a?(::BigDecimal)

        BigDecimal(value.to_s)
      end

      def mismatch_detail(other)
        return nil if unit.nil? || other.unit.nil?

        refusal = [resolved_unit, other.resolved_unit]
          .find { |r| !r.resolved? }
        return unresolved_detail(refusal) if refusal

        "#{resolved_unit.dimension_string} vs " \
          "#{other.resolved_unit.dimension_string}"
      end

      def unresolved_detail(result)
        return result.to_s if result.respond_to?(:reason)

        "#{result.expression} is a declared non-SI unit"
      end

      def ensure_convertible!(other)
        unless same_unit?(other)
          raise UnitMismatchError.new(unit, other.unit,
                                      mismatch_detail(other))
        end

        ensure_ratio_scale!(other)
      end

      # An interval or logarithmic scale needs more than a factor (and has
      # no plain sum), so only ratio-scale units convert.
      def ensure_ratio_scale!(other)
        [resolved_unit, other.resolved_unit].each do |resolved|
          next if resolved.scale == RATIO_SCALE

          raise UnitMismatchError.new(
            unit, other.unit,
            "#{resolved.expression} is on a #{resolved.scale || 'mixed'} scale"
          )
        end
      end

      # BigDecimal times an exact Rational, without rounding when the
      # product has a finite decimal form.
      def scale_decimal(decimal, factor)
        product = decimal.to_r * factor
        digits = terminating_digits(product.denominator)
        return BigDecimal(product, CONVERSION_PRECISION) unless digits

        scaled = product.numerator * ((10**digits) / product.denominator)
        BigDecimal("#{scaled}e-#{digits}")
      end

      # The k for which `denominator` divides 10**k, or nil if none does.
      def terminating_digits(denominator)
        rest, twos = strip_factor(denominator, 2)
        rest, fives = strip_factor(rest, 5)
        rest == 1 ? [twos, fives].max : nil
      end

      # `[n / prime**k, k]` for the largest k with prime**k dividing n.
      def strip_factor(number, prime)
        count = 0
        while (number % prime).zero?
          number /= prime
          count += 1
        end
        [number, count]
      end
    end
  end
end
