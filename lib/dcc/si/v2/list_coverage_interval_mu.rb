# frozen_string_literal: true

module Dcc::Si::V2
  class ListCoverageIntervalMU < CommonElements
    include ::Dcc::Si::Base::ListCoverageIntervalMU
  end
  Configuration.register_model(ListCoverageIntervalMU,
                               id: :listCoverageIntervalMU)
end
