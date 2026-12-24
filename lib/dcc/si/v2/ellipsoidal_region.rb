# frozen_string_literal: true

module Dcc::Si::V2
  class EllipsoidalRegion < CommonElements
    include ::Dcc::Si::Base::EllipsoidalRegion
  end
  Configuration.register_model(EllipsoidalRegion, id: :ellipsoidalRegion)
end
