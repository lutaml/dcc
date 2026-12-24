# frozen_string_literal: true

module Dcc
  module Si
    module Base
      # `si:listUnivariateUncType` — deprecated; choice of expandedUnc /
      # coverageInterval. Use `ListMeasurementUncertaintyUnivariate` instead.
      module ListUnivariateUnc
        # rubocop:disable Metrics/MethodLength -- one lutaml mapping
        # block, written the same way as every sibling D-SI module.
        def self.included(klass)
          klass.class_eval do
            attribute :expanded_unc, :expandedUnc
            attribute :coverage_interval, :coverageInterval

            xml do
              namespace ::Dcc::Namespace::Si
              element "listUnivariateUnc"
              ordered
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
