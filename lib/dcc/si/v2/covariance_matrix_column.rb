# frozen_string_literal: true

module Dcc::Si::V2
  class CovarianceMatrixColumn < CommonElements
    include ::Dcc::Si::Base::CovarianceMatrixColumn
  end
  Configuration.register_model(CovarianceMatrixColumn,
                               id: :covarianceMatrixColumn)
end
