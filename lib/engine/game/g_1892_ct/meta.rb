# frozen_string_literal: true

require_relative '../meta'

module Engine
  module Game
    module G1892CT
      module Meta
        include Game::Meta

        DEV_STAGE = :prealpha
        PROTOTYPE = true

        GAME_DESIGNER = 'AA'
        GAME_LOCATION = 'Levant & Egypt'
        GAME_INFO_URL = 'https://alexarnon.github.io/1892CT-docs/'
        GAME_RULES_URL = {
          'Summary' => 'https://alexarnon.github.io/1892CT-docs/summary/',
          'Tester Rules' => 'https://alexarnon.github.io/1892CT-docs/tester-rules/',
          'Tester Rules [PDF]' => 'https://alexarnon.github.io/1892CT-docs/downloads/1892CT_TESTER_RULES.pdf',
          'Full Rules' => 'https://alexarnon.github.io/1892CT-docs/rules/',
          'Full Rules [PDF]' => 'https://alexarnon.github.io/1892CT-docs/downloads/1892CT_RULES.pdf',
          'Map' => '/map/1892CT',
          'Tiles' => '/tiles/1892CT/all',
        }.freeze
        GAME_TITLE = '1892CT'

        PLAYER_RANGE = [2, 5].freeze
      end
    end
  end
end
