# frozen_string_literal: true

module Dcc::Si::V2
  class ListUnivariateUnc < CommonElements
    include ::Dcc::Si::Base::ListUnivariateUnc
  end
  Configuration.register_model(ListUnivariateUnc, id: :listUnivariateUnc)
end
