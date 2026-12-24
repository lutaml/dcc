# frozen_string_literal: true

module Dcc
  module Si
    module Base
      # `si:ellipsoidalRegionType` — multivariate coverage region given by a
      # covariance matrix, a coverage factor and a coverage probability.
      module EllipsoidalRegion
        # rubocop:disable Metrics/MethodLength -- one lutaml mapping
        # block, written the same way as every sibling D-SI module.
        def self.included(klass)
          klass.class_eval do
            attribute :covariance_matrix, :covarianceMatrix
            attribute :coverage_factor, :string
            attribute :coverage_probability, :string
            attribute :distribution, :string

            xml do
              namespace ::Dcc::Namespace::Si
              element "ellipsoidalRegion"
              ordered
              map_element "covarianceMatrix", to: :covariance_matrix
              map_element "coverageFactor", to: :coverage_factor
              map_element "coverageProbability", to: :coverage_probability
              map_element "distribution", to: :distribution
            end
          end
        end
        # rubocop:enable Metrics/MethodLength
      end
    end
  end
end
