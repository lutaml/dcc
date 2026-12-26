# frozen_string_literal: true

require "bigdecimal"

module Dcc
  module QuantityMath
    # A simple `(value, unit, uncertainty)` value object used by
    # `Dcc::QuantityMath::Real` for arithmetic. Immutable.
    #
    # `unit` stays the siunitx String as written. `resolved_unit` grounds it
    # in unitsdb through `Dcc::Si::UnitResolver` on first use. Arithmetic
    # needs the optional unitsml gem only to convert between different units.
    class Quantity
      RATIO_SCALE = "continuous_ratio"

      attr_reader :value, :unit, :uncertainty

      # Exact factor turning a value in `from` into a value in `to`; the
      # shared check `Matrix` and `Complex` use per element.
      #
      # @param to [String, nil] siunitx expression
      # @param from [String, nil] siunitx expression
      # @return [Rational]
      # @raise [UnitMismatchError] when the units cannot be converted
      def self.conversion_factor(to:, from:)
        new(value: 0, unit: to)
          .conversion_factor_from(new(value: 0, unit: from))
      end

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

      # Refuses a unit on an interval or logarithmic scale, for the
      # operations (`*`, `/`, `**`) that need a ratio scale. A quantity with
      # no unit, an unresolvable unit or a declared non-SI unit passes
      # unchecked, as does a unit when the resolver is unavailable.
      #
      # @param others [Array<Quantity>] further operands to check
      # @return [void]
      # @raise [ScaleError] when a resolved unit is not on a ratio scale
      def ensure_multiplicative!(*others)
        [self, *others].each do |quantity|
          next if quantity.unit.nil?

          resolved = quantity.resolved_unit
          next unless resolved.resolved?
          next if resolved.scale == RATIO_SCALE

          raise ScaleError.new(quantity.unit, resolved.scale)
        rescue ::Dcc::MissingDependencyError
          next
        end
      end

      # D-SI multiplication is juxtaposition. Division reverses the power
      # of every factor in the divisor, including its own \per terms.
      def product_unit(other, divide: false)
        ensure_multiplicative!(other)
        right = divide ? other.powered_unit(-1) : other.unit
        return right unless unit
        return unit unless right

        "#{unit}#{right}"
      end

      def powered_unit(exponent)
        ensure_multiplicative!
        return unit if unit.nil? || exponent == 1

        composed_power_unit(exponent)
      end

      def to_s
        u = uncertain? ? " ± #{uncertainty}" : ""
        n = unit ? " #{unit}" : ""
        "#{value}#{u}#{n}"
      end

      private

      # The powered unit string. An unresolvable unit — including one the
      # optional unitsml gem cannot resolve — stays the plain string form
      # (same contract as ensure_multiplicative!).
      def composed_power_unit(exponent)
        resolved = resolved_unit
        return "#{unit}^#{exponent}" unless resolved.resolved?

        resolved.components.map do |component|
          powered_term(component.token, component.power * exponent)
        end.join
      rescue ::Dcc::MissingDependencyError
        "#{unit}^#{exponent}"
      end

      def powered_term(token, power)
        prefix = power.negative? ? "\\per" : ""
        "#{prefix}#{token}#{power_suffix(power.abs)}"
      end

      def power_suffix(power)
        return "" if power == 1
        return "\\squared" if power == 2
        return "\\cubed" if power == 3

        # Parsed decimal powers are stored as exact Rationals.
        if power.is_a?(Rational)
          power = QuantityMath.scale_decimal(BigDecimal(1), power).to_s("F")
        end
        "\\tothe{#{power}}"
      end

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
      rescue ::Dcc::MissingDependencyError => e
        raise UnitMismatchError.new(unit, other.unit, e.message)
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

      def scale_decimal(decimal, factor)
        QuantityMath.scale_decimal(decimal, factor)
      end
    end
  end
end
