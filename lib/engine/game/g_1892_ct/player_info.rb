# frozen_string_literal: true

require_relative '../../player_info'

module Engine
  module Game
    module G1892CT
      class PlayerInfo < Engine::PlayerInfo
        NUMBERED_ROUNDS = %w[LR SR AR].freeze

        def round
          return super unless self.class::NUMBERED_ROUNDS.include?(round_name)

          "#{round_name} #{turn}.#{round_no}"
        end
      end
    end
  end
end
