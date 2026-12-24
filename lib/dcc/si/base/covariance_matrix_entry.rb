# frozen_string_literal: true

module Dcc
  module Si
    module Base
      # One `si:covariance` element of a covariance matrix column: a decimal
      # value and the unit it is stated in (for example `\kelvin\kelvin`).
      module CovarianceMatrixEntry
        # rubocop:disable Metrics/MethodLength -- one lutaml mapping
        # block, written the same way as every sibling D-SI module.
        def self.included(klass)
          klass.class_eval do
            attribute :value, :string
            attribute :unit, ::Dcc::Type::SiUnit

            xml do
              namespace ::Dcc::Namespace::Si
              element "covariance"
              ordered
              map_element "value", to: :value
              map_element "unit", to: :unit
            end
          end
        end
        # rubocop:enable Metrics/MethodLength
      end
    end
  end
end
