# frozen_string_literal: true

module Dcc::Si::V2
  class ListMeasurementUncertaintyUnivariate < CommonElements
    include ::Dcc::Si::Base::ListMeasurementUncertaintyUnivariate
  end
  Configuration.register_model(ListMeasurementUncertaintyUnivariate,
                               id: :listMeasurementUncertaintyUnivariate)
end
