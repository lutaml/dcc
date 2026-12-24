# frozen_string_literal: true

module Dcc::Si::V2
  class RectangularRegion < CommonElements
    include ::Dcc::Si::Base::RectangularRegion
  end
  Configuration.register_model(RectangularRegion, id: :rectangularRegion)
end
