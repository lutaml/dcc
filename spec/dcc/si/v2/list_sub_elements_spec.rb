# frozen_string_literal: true

require "spec_helper"
require "nokogiri"

# The sub-elements shared by si:realList and si:complexList. Each snippet is
# taken from the D-SI example fixtures and must come back from a
# parse -> serialize round trip with every unit string unchanged.
RSpec.describe "D-SI list sub-elements round trip" do # rubocop:disable RSpec/DescribeClass
  before(:all) { Dcc::Si::V2.load_all! } # rubocop:disable RSpec/BeforeAfterAll

  def unit_strings(xml)
    Nokogiri::XML(xml).xpath("//*[local-name()='unit']").map(&:text)
  end

  def round_trip(klass, xml)
    klass.from_xml(xml).to_xml
  end

  # The covariance matrix of UM25 in 2020-03-20-UM-IMPROVABLE-examples.xml.
  def covariance_matrix(open_tag = "<si:covarianceMatrix>")
    "#{open_tag}<si:column>" \
      "<si:covariance><si:value>0.050</si:value>" \
      "<si:unit>\\kelvin\\kelvin</si:unit></si:covariance>" \
      "<si:covariance><si:value>-0.003</si:value>" \
      "<si:unit>\\kelvin\\kelvin</si:unit></si:covariance>" \
      "</si:column><si:column>" \
      "<si:covariance><si:value>-0.003</si:value>" \
      "<si:unit>\\kelvin\\kelvin</si:unit></si:covariance>" \
      "<si:covariance><si:value>0.105</si:value>" \
      "<si:unit>\\milli\\kelvin\\milli\\kelvin</si:unit></si:covariance>" \
      "</si:column></si:covarianceMatrix>"
  end

  def region_body
    "#{covariance_matrix}" \
      "<si:coverageFactor>2.45</si:coverageFactor>" \
      "<si:coverageProbability>0.95</si:coverageProbability>" \
      "<si:distribution>normal-bivariate</si:distribution>"
  end

  describe Dcc::Si::V2::CovarianceMatrix do
    let(:xml) do
      covariance_matrix('<si:covarianceMatrix xmlns:si="https://ptb.de/si">')
    end

    it "reads its columns and their covariances" do
      matrix = described_class.from_xml(xml)

      expect(matrix.columns.map { |c| c.covariances.size }).to eq([2, 2])
    end

    it "keeps every covariance unit string" do
      expect(unit_strings(round_trip(described_class, xml)))
        .to eq(unit_strings(xml))
    end
  end

  [Dcc::Si::V2::EllipsoidalRegion,
   Dcc::Si::V2::RectangularRegion].each do |klass|
    describe klass do
      let(:tag) { klass.mappings_for(:xml).root_element }
      let(:xml) do
        "<si:#{tag} xmlns:si=\"https://ptb.de/si\">" \
          "#{region_body}</si:#{tag}>"
      end

      it "reads the matrix, coverage factor and probability" do
        model = klass.from_xml(xml)

        expect([model.covariance_matrix.columns.size, model.coverage_factor,
                model.coverage_probability, model.distribution])
          .to eq([2, "2.45", "0.95", "normal-bivariate"])
      end

      it "keeps every unit string of the covariance matrix" do
        expect(unit_strings(round_trip(klass, xml))).to eq(unit_strings(xml))
      end

      it "keeps the distribution" do
        expect(round_trip(klass, xml)).to include("normal-bivariate")
      end
    end
  end

  describe Dcc::Si::V2::ListUnivariateUnc do
    let(:xml) do
      '<si:listUnivariateUnc xmlns:si="https://ptb.de/si"><si:expandedUnc>' \
        "<si:uncertainty>0.01</si:uncertainty>" \
        "<si:coverageFactor>4</si:coverageFactor>" \
        "<si:coverageProbability>1.05</si:coverageProbability>" \
        "<si:distribution>normal</si:distribution>" \
        "</si:expandedUnc></si:listUnivariateUnc>"
    end

    it "reads the expanded uncertainty" do
      expect(described_class.from_xml(xml).expanded_unc.uncertainty)
        .to eq("0.01")
    end

    it "writes the expanded uncertainty back unchanged" do
      expect(round_trip(described_class, xml))
        .to include("<si:uncertainty>0.01</si:uncertainty>",
                    "<si:distribution>normal</si:distribution>")
    end
  end

  describe Dcc::Si::V2::ListMeasurementUncertaintyUnivariate do
    let(:xml) do
      '<si:listMeasurementUncertaintyUnivariate xmlns:si="https://ptb.de/si">' \
        "<si:expandedUnc><si:uncertainty>0.02</si:uncertainty>" \
        "<si:coverageFactor>2</si:coverageFactor></si:expandedUnc>" \
        "</si:listMeasurementUncertaintyUnivariate>"
    end

    it "reads the deprecated expandedUnc alternative" do
      expect(described_class.from_xml(xml).expanded_unc.coverage_factor)
        .to eq("2")
    end

    it "writes it back unchanged" do
      expect(round_trip(described_class, xml))
        .to include("<si:uncertainty>0.02</si:uncertainty>")
    end

    context "with a coverageIntervalMU, typed si:coverageIntervalType" do
      let(:xml) do
        "<si:listMeasurementUncertaintyUnivariate " \
          'xmlns:si="https://ptb.de/si">' \
          "<si:coverageIntervalMU>" \
          "<si:standardUnc>0.015</si:standardUnc>" \
          "<si:intervalMin>9.9</si:intervalMin>" \
          "<si:intervalMax>10.1</si:intervalMax>" \
          "<si:coverageProbability>0.95</si:coverageProbability>" \
          "<si:distribution>normal</si:distribution>" \
          "</si:coverageIntervalMU>" \
          "</si:listMeasurementUncertaintyUnivariate>"
      end

      it "reads standardUnc" do
        expect(described_class.from_xml(xml).coverage_interval_mu.standard_unc)
          .to eq("0.015")
      end

      it "writes standardUnc back" do
        expect(round_trip(described_class, xml))
          .to include("<si:standardUnc>0.015</si:standardUnc>")
      end

      it "writes the interval, probability and distribution back" do
        expect(round_trip(described_class, xml))
          .to include("<si:intervalMin>9.9</si:intervalMin>",
                      "<si:intervalMax>10.1</si:intervalMax>",
                      "<si:coverageProbability>0.95</si:coverageProbability>",
                      "<si:distribution>normal</si:distribution>")
      end
    end
  end
end
