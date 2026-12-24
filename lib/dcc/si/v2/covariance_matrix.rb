# frozen_string_literal: true

module Dcc::Si::V2
  class CovarianceMatrix < CommonElements
    include ::Dcc::Si::Base::CovarianceMatrix
  end
  Configuration.register_model(CovarianceMatrix, id: :covarianceMatrix)
end
