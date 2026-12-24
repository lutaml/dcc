# frozen_string_literal: true

module Dcc
  module Si
    module Base
      # One `si:column` element of a covariance matrix: its covariance
      # entries, in matrix order.
      module CovarianceMatrixColumn
        def self.included(klass)
          klass.class_eval do
            attribute :covariances, :covarianceMatrixEntry, collection: true

            xml do
              namespace ::Dcc::Namespace::Si
              element "column"
              ordered
              map_element "covariance", to: :covariances
            end
          end
        end
      end
    end
  end
end
