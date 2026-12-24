# frozen_string_literal: true

require "spec_helper"
require "bigdecimal"

# The file name is set by the card; it covers Real and Quantity together.
RSpec.describe Dcc::QuantityMath::Real do # rubocop:disable RSpec/SpecFilePathFormat
  def real(value, unit = nil)
    described_class.new(value: value, unit: unit)
  end

  let(:celsius) { real(20, "\\degreeCelsius") }
  let(:kelvin) { real(20, "\\kelvin") }
  let(:two) { real(2) }

  describe "scale legality gate on an interval scale" do
    it "refuses \\degreeCelsius * 2" do
      expect { celsius * two }.to raise_error(
        Dcc::QuantityMath::ScaleError, /continuous_interval/
      )
    end

    it "names the offending unit on the error" do
      expect { celsius * two }.to raise_error(
        an_instance_of(Dcc::QuantityMath::ScaleError)
          .and(having_attributes(unit: "\\degreeCelsius")),
      )
    end

    it "refuses 2 * \\degreeCelsius" do
      expect { two * celsius }
        .to raise_error(Dcc::QuantityMath::ScaleError)
    end

    it "refuses \\degreeCelsius / 2" do
      expect { celsius / two }.to raise_error(Dcc::QuantityMath::ScaleError)
    end

    it "refuses 2 / \\degreeCelsius" do
      expect { two / celsius }.to raise_error(Dcc::QuantityMath::ScaleError)
    end

    it "refuses a power" do
      expect { celsius**2 }.to raise_error(Dcc::QuantityMath::ScaleError)
    end

    it "is an ArgumentError" do
      expect(Dcc::QuantityMath::ScaleError.ancestors)
        .to include(ArgumentError)
    end
  end

  describe "scale legality gate on a ratio scale" do
    it "allows \\kelvin * 2" do
      expect((kelvin * two).value).to eq(BigDecimal(40))
    end

    it "keeps the unit through a product" do
      expect((kelvin * two).unit).to eq("\\kelvin")
    end

    it "allows division" do
      expect((kelvin / two).value).to eq(BigDecimal(10))
    end

    it "allows a power" do
      expect((kelvin**2).value).to eq(BigDecimal(400))
    end
  end

  describe "scale legality gate on Complex" do
    def complex(unit)
      Dcc::QuantityMath::Complex.cartesian(real: real(1, unit),
                                           imag: real(2, unit))
    end

    let(:z_celsius) { complex("\\degreeCelsius") }
    let(:z_kelvin) { complex("\\kelvin") }

    it "refuses multiplying an interval-scale complex" do
      expect { z_celsius * z_kelvin }
        .to raise_error(Dcc::QuantityMath::ScaleError, /continuous_interval/)
    end

    it "refuses an interval-scale divisor" do
      expect { z_kelvin / z_celsius }
        .to raise_error(Dcc::QuantityMath::ScaleError)
    end

    it "refuses dividing an interval-scale complex" do
      expect { z_celsius / z_kelvin }
        .to raise_error(Dcc::QuantityMath::ScaleError)
    end

    it "allows a ratio-scale product" do
      expect((z_kelvin * z_kelvin).real.value).to eq(BigDecimal(-3))
    end

    it "allows a unitless product" do
      expect((complex(nil) * complex(nil)).imag.value).to eq(BigDecimal(4))
    end
  end

  describe "scale legality gate on units that cannot be judged" do
    it "lets unitless quantities through" do
      expect((two * two).value).to eq(BigDecimal(4))
    end

    it "lets an unresolvable unit through" do
      expect((real(3, "\\notaunit") * two).value).to eq(BigDecimal(6))
    end

    it "lets a declared non-SI unit through" do
      expect((real(3, "|bushel") * two).value).to eq(BigDecimal(6))
    end
  end
end
