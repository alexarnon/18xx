# frozen_string_literal: true

require_relative '../../player'

module Engine
  module Game
    module G1892CT
      class Player < Engine::Player
        attr_reader :loans
        attr_accessor :short_term_loans, :short_term_return

        def initialize(id, name)
          @loans = []
          @short_term_loans = 0
          @short_term_return = 0
          super
        end
      end
    end
  end
end
