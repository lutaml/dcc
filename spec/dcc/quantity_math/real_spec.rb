# frozen_string_literal: true

require "spec_helper"
require "bigdecimal"

RSpec.describe Dcc::QuantityMath::Real do
  let(:ten_k) do
    described_class.new(value: BigDecimal(10), unit: "\\kelvin",
                        uncertainty: BigDecimal("0.1"))
  end
  let(:twenty_k) do
    described_class.new(value: BigDecimal(20), unit: "\\kelvin",
                        uncertainty: BigDecimal("0.2"))
  end

  context "without unitsml" do
    let(:ohms) { described_class.new(value: 2, unit: "\\ohm") }

    before do
      error = Dcc::MissingDependencyError.new(
        gem_name: "unitsml", feature: Dcc::Si::UnitResolver::FEATURE,
      )
      allow(Dcc::Si::UnitResolver).to receive(:resolve).and_raise(error)
    end

    it "multiplies a quantity by a unitless scalar" do
      kelvin = described_class.new(value: 1, unit: "\\kelvin")
      expect(kelvin * described_class.new(value: 2))
        .to have_attributes(value: BigDecimal(2), unit: "\\kelvin")
    end

    it "divides quantities with the same unit" do
      divisor = described_class.new(value: 1, unit: "\\ohm")
      expect(ohms / divisor)
        .to have_attributes(value: BigDecimal(2), unit: "\\ohm\\cdot\\ohm^-1")
    end

    it "raises a quantity to a power" do
      expect((ohms**2).value).to eq(BigDecimal(4))
    end

    it "reports mismatched units on addition" do
      expect { ohms + ten_k }
        .to raise_error(Dcc::QuantityMath::UnitMismatchError, /ohm.*kelvin/)
    end

    it "refuses subtraction when conversion is unavailable" do
      kilo_ohms = described_class.new(value: 1, unit: "\\kilo\\ohm")
      expect { ohms - kilo_ohms }
        .to raise_error(Dcc::QuantityMath::UnitMismatchError, /ohm.*kilo/)
    end
  end

  describe "#+" do
    it "adds values and propagates uncertainty via RSS" do
      sum = ten_k + twenty_k
      expect(sum.value).to eq(BigDecimal(30))
      expected_unc = BigDecimal(Math.sqrt((0.1**2) + (0.2**2)).to_s)
        .round(10)
      expect(sum.uncertainty.round(10)).to eq(expected_unc)
    end

    it "raises on unit mismatch" do
      other = described_class.new(value: 5, unit: "\\meter", uncertainty: 0.1)
      expect { ten_k + other }.to raise_error(ArgumentError, /unit mismatch/)
    end

    context "with units of the same dimension" do
      let(:ohms) { described_class.new(value: 100, unit: "\\ohm") }
      let(:kilo_ohms) do
        described_class.new(value: BigDecimal("0.5"), unit: "\\kilo\\ohm")
      end

      it "converts the other operand into its own unit exactly" do
        sum = ohms + kilo_ohms
        expect([sum.value, sum.unit]).to eq([BigDecimal(600), "\\ohm"])
      end

      it "keeps the left operand's unit when it is the larger one" do
        sum = kilo_ohms + ohms
        expect([sum.value, sum.unit])
          .to eq([BigDecimal("0.6"), "\\kilo\\ohm"])
      end

      it "scales the other operand's uncertainty by the same factor" do
        a = described_class.new(value: 100, unit: "\\ohm", uncertainty: 3)
        b = described_class.new(value: BigDecimal("0.5"),
                                unit: "\\kilo\\ohm",
                                uncertainty: BigDecimal("0.004"))
        expect((a + b).uncertainty).to eq(BigDecimal(5)) # sqrt(3² + 4²)
      end

      it "is exact when the product terminates though the factor does not" do
        hour = described_class.new(value: 1, unit: "\\hour")
        minute = described_class.new(value: 30, unit: "\\minute")
        expect((hour + minute).value).to eq(BigDecimal("1.5"))
      end

      it "carries Infinity through the conversion as same-unit sums do" do
        infinite = described_class.new(value: BigDecimal("Infinity"),
                                       unit: "\\kilo\\ohm")
        sum = ohms + infinite
        expect([sum.value.infinite?, sum.unit]).to eq([1, "\\ohm"])
      end

      it "carries NaN through the conversion as same-unit sums do" do
        nan = described_class.new(value: BigDecimal("NaN"),
                                  unit: "\\kilo\\ohm",
                                  uncertainty: BigDecimal("NaN"))
        sum = ohms - nan
        expect([sum.value.nan?, sum.unit]).to eq([true, "\\ohm"])
      end

      it "keeps CONVERSION_PRECISION digits for a non-terminating result" do
        hour = described_class.new(value: 1, unit: "\\hour")
        minute = described_class.new(value: 1, unit: "\\minute")
        error = ((hour + minute).value - Rational(61, 60)).abs
        expect(error).to be < BigDecimal("1e-28")
      end
    end

    it "raises UnitMismatchError naming both units for other dimensions" do
      ohms = described_class.new(value: 100, unit: "\\ohm")
      expect { ohms + ten_k }.to raise_error(
        Dcc::QuantityMath::UnitMismatchError,
        /"\\\\ohm" vs "\\\\kelvin"/,
      ) { |e| expect([e.left_unit, e.right_unit]).to eq(["\\ohm", "\\kelvin"]) }
    end

    it "refuses an interval-scale unit even of the same dimension" do
      celsius = described_class.new(value: 1, unit: "\\degreeCelsius")
      expect { ten_k + celsius }.to raise_error(
        Dcc::QuantityMath::UnitMismatchError, /continuous_interval/
      )
    end

    it "compares a quantity without a unit to one with a unit as mismatched" do
      bare = described_class.new(value: 1)
      expect { bare + ten_k }
        .to raise_error(Dcc::QuantityMath::UnitMismatchError)
    end
  end

  describe "#-" do
    it "subtracts values and propagates via RSS" do
      diff = twenty_k - ten_k
      expect(diff.value).to eq(BigDecimal(10))
      expect(diff.uncertainty).to be_a(BigDecimal)
    end

    it "converts the other operand into its own unit" do
      ohms = described_class.new(value: 600, unit: "\\ohm")
      kilo_ohms = described_class.new(value: BigDecimal("0.5"),
                                      unit: "\\kilo\\ohm")
      expect((ohms - kilo_ohms).value).to eq(BigDecimal(100))
    end

    it "raises UnitMismatchError for other dimensions" do
      ohms = described_class.new(value: 100, unit: "\\ohm")
      expect { ohms - ten_k }
        .to raise_error(Dcc::QuantityMath::UnitMismatchError, /\\kelvin/)
    end
  end

  describe "#same_unit?" do
    it "compares dimensions, not strings" do
      ohms = described_class.new(value: 1, unit: "\\ohm")
      kilo_ohms = described_class.new(value: 1, unit: "\\kilo\\ohm")
      expect([ohms.same_unit?(kilo_ohms), ohms.same_unit?(ten_k)])
        .to eq([true, false])
    end

    it "does not resolve identical unit strings" do
      allow(Dcc::Si::UnitResolver).to receive(:resolve)
      ten_k.same_unit?(twenty_k)
      expect(Dcc::Si::UnitResolver).not_to have_received(:resolve)
    end
  end

  describe "#*" do
    it "multiplies values with fractional uncertainty" do
      product = ten_k * twenty_k
      expect(product.value).to eq(BigDecimal(200))
      expect(product.uncertainty).to be_a(BigDecimal)
    end
  end

  describe "#/" do
    it "divides values with fractional uncertainty" do
      ratio = twenty_k / ten_k
      expect(ratio.value).to eq(BigDecimal(2))
      expect(ratio.uncertainty).to be_a(BigDecimal)
    end
  end

  describe "#**" do
    it "raises to power with derivative-based uncertainty" do
      square = ten_k**2
      expect(square.value).to eq(BigDecimal(100))
      expect(square.uncertainty).to eq(BigDecimal(2)) # |2 * 10 * 0.1| = 2
    end
  end

  describe "addition after arithmetic" do
    let(:volts) { described_class.new(value: 10, unit: "\\volt") }
    let(:amps) { described_class.new(value: 2, unit: "\\ampere") }
    let(:ohm) { described_class.new(value: 1, unit: "\\ohm") }

    it "adds resistance after dividing voltage by current" do
      resistance = volts / amps
      expect((resistance + ohm).value).to eq(6)
      sum = ohm + resistance
      expect([sum.value, sum.unit]).to eq([6, "\\ohm"])
    end

    it "converts a prefixed product in either direction" do
      product = described_class.new(value: 1, unit: "\\kilo\\ohm") * amps
      expect((product + volts).value).to eq(BigDecimal("2.01"))
      expect((volts + product).value).to eq(2010)
    end

    it "retains the base unit when squaring current" do
      square = described_class.new(value: 1, unit: "\\ampere\\squared")
      expect(((amps**2) + square).value).to eq(5)
    end

    it "inverts every term of a powered quotient" do
      reciprocal = described_class.new(value: 1) / ((volts / amps)**2)
      inverse = described_class.new(value: 1, unit: "\\per\\ohm\\squared")
      expect((inverse + reciprocal).value).to eq(BigDecimal("1.04"))
    end

    it "keeps decimal powers parseable when inverting a unit" do
      root = described_class.new(value: 2, unit: "\\ampere\\tothe{0.5}")
      inverse = described_class.new(value: 1) / root
      expect(inverse.resolved_unit.dimension).to eq({ I: Rational(-1, 2) })
    end

    it "raises the prefix factor along with the unit" do
      fourth = described_class.new(value: 2, unit: "\\kilo\\ohm")**4
      base = described_class.new(value: 1, unit: "\\ohm\\tothe{4}")
      expect((base + fourth).value).to eq(16_000_000_000_001)
    end
  end

  describe "#to_s" do
    it "includes value, uncertainty, and unit" do
      expect(ten_k.to_s).to include("0.1")
      expect(ten_k.to_s).to include("\\kelvin")
    end
  end
end
