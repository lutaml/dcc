# frozen_string_literal: true

module Dcc::Si::V2
  class CovarianceMatrixEntry < CommonElements
    include ::Dcc::Si::Base::CovarianceMatrixEntry
  end
  Configuration.register_model(CovarianceMatrixEntry,
                               id: :covarianceMatrixEntry)
end
