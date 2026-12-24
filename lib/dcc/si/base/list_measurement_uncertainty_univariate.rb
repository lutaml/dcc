# frozen_string_literal: true

module Dcc
  module Si
    module Base
      # `si:listMeasurementUncertaintyUnivariateType` — choice of standardMU /
      # expandedMU / coverageIntervalMU, plus the deprecated expandedUnc and
      # coverageInterval. Modeled as optional attributes, like its sibling
      # `MeasurementUncertaintyUnivariate`.
      module ListMeasurementUncertaintyUnivariate
        # rubocop:disable Metrics/MethodLength -- one lutaml mapping
        # block, written the same way as every sibling D-SI module.
        def self.included(klass)
          klass.class_eval do
            attribute :standard_mu, :standardMU
            attribute :expanded_mu, :expandedMU
            attribute :coverage_interval_mu, :listCoverageIntervalMU
            attribute :expanded_unc, :expandedUnc
            attribute :coverage_interval, :coverageInterval

            xml do
              namespace ::Dcc::Namespace::Si
              element "listMeasurementUncertaintyUnivariate"
              ordered
              map_element "standardMU", to: :standard_mu
              map_element "expandedMU", to: :expanded_mu
              map_element "coverageIntervalMU", to: :coverage_interval_mu
              map_element "expandedUnc", to: :expanded_unc
              map_element "coverageInterval", to: :coverage_interval
            end
          end
        end
        # rubocop:enable Metrics/MethodLength
      end
    end
  end
end
