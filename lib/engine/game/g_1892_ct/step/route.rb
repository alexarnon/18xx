# frozen_string_literal: true

require_relative '../../../step/route'

module Engine
  module Game
    module G1892CT
      module Step
        class Route < Engine::Step::Route
          def process_run_routes(action)
            super
            @game.reach_destinations!(action.routes)
          end
        end
      end
    end
  end
end
