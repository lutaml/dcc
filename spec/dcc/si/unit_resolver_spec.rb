# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"

RSpec.describe Dcc::Si::UnitResolver do
  def resolve(expression)
    described_class.resolve(expression)
  end

  describe "\\kilo\\ohm" do
    subject(:result) { resolve("\\kilo\\ohm") }

    it "resolves to ohm with factor 1000" do
      expect(result).to have_attributes(
        resolved?: true, factor: Rational(1000), unitsdb_ids: ["p:kilo",
                                                               "u:ohm"]
      )
    end

    it "carries the resistance dimension, scale and quantity kind" do
      expect(result).to have_attributes(
        dimension: { L: 2, M: 1, T: -3, I: -2 },
        scale: "continuous_ratio",
        quantity_kinds: ["electric_resistance"],
      )
    end
  end

  it "resolves \\per\\kelvin to dimension Θ^-1" do
    result = resolve("\\per\\kelvin")

    expect(result).to have_attributes(dimension: { Θ: -1 },
                                      dimension_string: "Θ^-1",
                                      factor: 1)
  end

  it "gives \\degreeCelsius an interval scale with its kelvin offset" do
    expect(resolve("\\degreeCelsius")).to have_attributes(
      scale: "continuous_interval", offset: Rational("273.15"),
      dimension: { Θ: 1 }, unitsdb_ids: ["u:degree_Celsius"]
    )
  end

  it "returns a Refusal naming an unknown token" do
    result = resolve("\\metre\\teperatur")

    expect(result).to be_a(Dcc::Si::Refusal).and have_attributes(
      resolved?: false, token: "\\teperatur", reason: :unknown_unit,
    )
  end

  it "refuses an expression the D-SI grammar rejects" do
    expect(resolve("metre")).to have_attributes(reason: :unparseable,
                                                token: "metre")
  end

  it "combines factors and dimensions across terms" do
    result = resolve("\\kilo\\metre\\per\\hour")

    expect(result).to have_attributes(
      factor: Rational(1000, 3600), dimension: { L: 1, T: -1 },
      scale: "continuous_ratio", quantity_kinds: []
    )
  end

  it "applies powers to the prefix factor and the dimension" do
    expect(resolve("\\centi\\metre\\cubed")).to have_attributes(
      factor: Rational(1, 1_000_000), dimension: { L: 3 },
    )
  end

  it "reads the D-SI \\deca spelling as the unitsdb deka prefix" do
    expect(resolve("\\deca\\metre")).to have_attributes(
      factor: 10, unitsdb_ids: ["p:deka", "u:meter"],
    )
  end

  it "refuses a unit unitsdb gives no conversion factor" do
    expect(resolve("\\tonne")).to have_attributes(reason: :no_conversion,
                                                  token: "\\tonne")
  end

  it "keeps fractional powers exact when the factor is 1" do
    expect(resolve("\\ampere\\tothe{-0.5}")).to have_attributes(
      dimension: { I: Rational(-1, 2) }, factor: 1,
    )
  end

  it "refuses a fractional power of a non-unit factor" do
    expect(resolve("\\kilo\\metre\\tothe{0.5}")).to have_attributes(
      reason: :inexact_factor, token: "\\kilo\\metre",
    )
  end

  it "treats \\percent as dimensionless with factor 1/100" do
    expect(resolve("\\percent")).to have_attributes(
      dimensionless?: true, dimension_string: "1", factor: Rational(1, 100),
    )
  end

  it "refuses an interval-scale unit inside a compound" do
    expect(resolve("\\degreeCelsius\\per\\second")).to have_attributes(
      reason: :non_ratio_scale_in_compound, token: "\\degreeCelsius",
    )
  end

  it "keeps a |non-SI declaration whole and never maps it to SI" do
    result = resolve("|\\kilo\\metre")

    expect(result).to be_a(Dcc::Si::DeclaredNonSi).and have_attributes(
      resolved?: false, declaration: "\\kilo\\metre",
    )
  end

  it "raises a clear error when unitsml is not installed" do
    allow(described_class).to receive(:require).with("unitsml")
      .and_raise(LoadError)

    expect { described_class.load_dependencies! }
      .to raise_error(Dcc::MissingDependencyError, /'unitsml' gem is required/)
  end

  context "when unitsml is not installed and nothing is loaded yet" do
    around do |example|
      loaded = described_class.instance_variable_get(:@artifact)
      described_class.instance_variable_set(:@artifact, nil)
      example.run
    ensure
      described_class.instance_variable_set(:@artifact, loaded)
    end

    before do
      hide_const("Parsanol")
      allow(described_class).to receive(:require).with("unitsml")
        .and_raise(LoadError)
    end

    it "raises the clear error from resolve, not a NameError" do
      expect { resolve("\\metre") }
        .to raise_error(Dcc::MissingDependencyError, /'unitsml' gem/)
    end
  end

  # lib/ code loads only through the autoload entries in lib/dcc/si.rb, so
  # loading the resolver must leave ResolvedUnit, Refusal and DeclaredNonSi
  # pending. A fresh process keeps this suite's loaded constants out.
  describe "loading" do
    let(:autoload_probe) do
      <<~RUBY
        require "dcc"
        Dcc::Si::UnitResolver
        print %i[ResolvedUnit Refusal DeclaredNonSi]
          .map { |name| Dcc::Si.autoload?(name) ? 1 : 0 }.join(",")
      RUBY
    end

    let(:pending_autoloads) do
      lib = File.expand_path("../../../lib", __dir__)
      out, err, status = Open3.capture3(RbConfig.ruby, "-I#{lib}", "-e",
                                        autoload_probe)
      raise "probe failed: #{err}" unless status.success?

      out
    end

    it "leaves ResolvedUnit, Refusal and DeclaredNonSi to autoload" do
      expect(pending_autoloads).to eq("1,1,1")
    end
  end
end
