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

        OPTIONAL_RULES = [
          {
            sym: :core_only,
            short_name: 'Variant: Core only',
            desc: 'Only the Core privates are in play (CTCo, BTLC, SCMC, DT&E, CdCS, DLEg, SSSC)',
          },
          {
            sym: :core_optional_1,
            short_name: 'Variant: Core + Optional 1',
            desc: 'Core privates plus Optional 1 (ATCo, 2PT, SD&O, Mt&B, 3TR)',
          },
          {
            sym: :core_optional_2,
            short_name: 'Variant: Core + Optional 2',
            desc: 'Core privates plus Optional 2 (PhSN, DALi, ANCo)',
          },
          {
            sym: :core_random,
            short_name: 'Variant: Core + random Optionals',
            desc: 'Core privates plus 3 random Optional 1 privates and 2 random Optional 2 privates',
          },
          {
            sym: :single_loan_round,
            default: true,
            short_name: 'Single Loan Round before SR+AR loop',
            desc: 'After an Auction Round in which items were auctioned, play returns to the Stock Round instead of '\
                  'the Loan Round',
          },
          {
            sym: :nationalization_removes_trains,
            default: true,
            short_name: 'Nationalization removes trains',
            desc: 'Each nationalized Corp removes up to 2 trains from the depot, skipping the current train type',
          },
          {
            sym: :allow_resignation,
            default: true,
            short_name: 'Allow resignation',
            desc: 'A player may request to resign; the request takes effect at the start of the next Bank Round',
          },
          {
            sym: :fix_prime_rate,
            default: true,
            short_name: 'Fixed Prime Rate',
            desc: 'Fixes the effective Prime Rate (Prime, one step up during WWI) at the start of each Bank Round '\
                  'and of each Operating Round set; loans taken or removed in the meantime change it only from '\
                  'the next fixing',
          },
          {
            sym: :multi_bids,
            default: false,
            short_name: 'Multi Bids',
            desc: 'During the Auction Round, draft overbids on multiple lots and submit them together in one turn.',
          },
          {
            sym: :silent_partners,
            default: false,
            short_name: 'Silent Partners',
            desc: 'Adds two auctionable privates that advance cash and deduct the greater of 150% of the advance '\
                  'or 10% of the positive score before Silent Partner deductions, rounded down. '\
                  'Early is available in Yellow and Late in Brown.',
          },
          {
            sym: :alternative_destination_bonus,
            default: false,
            short_name: 'Alternative Destination Bonus',
            desc: 'Reserve the last station token instead of shares. The first destination unlocks the token for '\
                  'placement at its usual cost. The second pays the greater of 200 L or twice CMV into the Treasury. '\
                  'The bonus is excluded from dividends.',
          },
        ].freeze

        MUTEX_RULES = [%i[core_only core_optional_1 core_optional_2 core_random]].freeze
      end
    end
  end
end
