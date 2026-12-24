# frozen_string_literal: true

module Dcc
  module Si
    module Base
      # `si:covarianceMatrixType` — the columns of a covariance matrix.
      module CovarianceMatrix
        def self.included(klass)
          klass.class_eval do
            attribute :columns, :covarianceMatrixColumn, collection: true

            xml do
              namespace ::Dcc::Namespace::Si
              element "covarianceMatrix"
              ordered
              map_element "column", to: :columns
            end
          end
        end
      end
    end
  end
end
