# frozen_string_literal: true

require_relative 'auctions'
require_relative 'company'
require_relative 'elimination'
require_relative 'entities'
require_relative 'map'
require_relative 'meta'
require_relative 'player'
require_relative 'player_info'
require_relative 'resignation'
require_relative 'short_term_loans'
require_relative 'short_term_loan_slot'
require_relative 'silent_partners'
require_relative '../base'
require_relative '../../loan'
require_relative '../stubs_are_restricted'

module Engine
  module Game
    module G1892CT
      class Game < Game::Base
        include_meta(G1892CT::Meta)
        include Entities
        include Map
        include StubsAreRestricted
        include Auctions
        include ShortTermLoans
        include Elimination
        include Resignation
        include SilentPartners

        attr_reader :reserved_train, :auction_items, :pending_presidents_shares, :pending_investor_corporation,
                    :loan_pool, :bio_last_dividend, :fixed_prime_rate, :fixed_prime_period

        COMPANY_CLASS = G1892CT::Company
        PLAYER_CLASS = G1892CT::Player

        CURRENCY_FORMAT_STR = '%s L'

        BANK_CASH = :unlimited

        CERT_LIMIT = { 2 => 24, 3 => 21, 4 => 18, 5 => 15 }.freeze

        STARTING_CASH = { 2 => 300, 3 => 200, 4 => 150, 5 => 120 }.freeze

        CAPITALIZATION = :incremental

        MUST_SELL_IN_BLOCKS = true

        MARKET = [
          %w[90 99 109 115 124 132 141 151 180 215 260 310 375 450],
          %w[82 95p 100 106 113 121 130 139 165 200 240 285 345 415],
          %w[75 82 89 95 103 111 120 130 155 185 225 270 320],
          %w[69 75 81 87 93 100x 108 116 140 170 200 235],
          %w[64 69 74 80p 85 91 97 111 130 155 185],
          %w[59b 64 68 71 76 81 90 101 120 140],
          %w[50b 56b 62 66 70 75 83 93],
          %w[40b 50b 55b 60 64 67p 75],
          %w[30b 40b 50b 55b 60],
          %w[20b 30b 40b 50b 55b],
          %w[10b 20b 30b 40b 50b],
        ].freeze

        STOCKMARKET_COLORS = Base::STOCKMARKET_COLORS.merge(
          par: :yellow,
          par_1: :black,
          multiple_buy: :gray,
        ).freeze

        MARKET_TEXT = Base::MARKET_TEXT.merge(
          par_1: 'WWI Corp Start (Black and Grey phases)',
          multiple_buy: 'Certs not counted towards cert limit; President can buy 2 shares; move up 2 on sell out',
        ).freeze

        PHASES = [
          {
            name: 'A',
            on: '2T',
            train_limit: 4,
            tiles: [:yellow],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'B',
            on: '3T',
            train_limit: 4,
            tiles: %i[yellow green],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'C',
            on: '2+2',
            train_limit: 4,
            tiles: %i[yellow green],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'D',
            on: '3+1',
            train_limit: 3,
            tiles: %i[yellow green brown],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'E',
            on: '2D+2',
            train_limit: 3,
            tiles: %i[yellow green brown],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'F',
            on: '2+2W',
            train_limit: 2,
            tiles: %i[yellow green brown black],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'G',
            on: '5T',
            train_limit: 2,
            tiles: %i[yellow green brown black gray],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'H',
            on: '4E',
            train_limit: 2,
            tiles: %i[yellow green brown black gray],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
          {
            name: 'I',
            on: '3D+3',
            train_limit: 2,
            tiles: %i[yellow green brown black gray],
            operating_rounds: 2,
            status: %w[can_buy_companies],
          },
        ].freeze

        TRAINS = [
          {
            name: '2T',
            distance: 2,
            price: 80,
            rusts_on: '2+2',
            num: 5,
          },
          {
            name: '3T',
            distance: 3,
            price: 180,
            rusts_on: '2D+2',
            num: 4,
          },
          {
            name: '2+2',
            distance: [{ 'nodes' => ['town'], 'pay' => 2, 'visit' => 2 },
                       { 'nodes' => %w[city offboard town], 'pay' => 2, 'visit' => 2 }],
            price: 300,
            rusts_on: '2+2W',
            num: 3,
          },
          {
            name: '3+1',
            distance: [{ 'nodes' => ['town'], 'pay' => 1, 'visit' => 1 },
                       { 'nodes' => %w[city offboard town], 'pay' => 3, 'visit' => 3 }],
            price: 500,
            rusts_on: '3D+3',
            num: 3,
          },
          {
            name: '2D+2',
            distance: [{ 'nodes' => ['town'], 'pay' => 2, 'visit' => 2 },
                       { 'nodes' => %w[city offboard town], 'pay' => 2, 'visit' => 2, 'multiplier' => 2 }],
            price: 500,
            rusts_on: '5T',
            num: 2,
          },
          {
            name: '2+2W',
            distance: [{ 'nodes' => ['town'], 'pay' => 2, 'visit' => 2 },
                       { 'nodes' => %w[city offboard town], 'pay' => 2, 'visit' => 2 }],
            price: 450,
            rusts_on: '3D+3',
            num: 2,
          },
          {
            name: '5T',
            distance: 5,
            price: 700,
            num: 2,
          },
          {
            name: '4E',
            distance: [{ 'nodes' => %w[city offboard], 'pay' => 4, 'visit' => 4 },
                       { 'nodes' => ['town'], 'pay' => 0, 'visit' => 99 }],
            price: 850,
            num: 2,
          },
          {
            name: '3D+3',
            distance: [{ 'nodes' => ['town'], 'pay' => 3, 'visit' => 3 },
                       { 'nodes' => %w[city offboard town], 'pay' => 3, 'visit' => 3, 'multiplier' => 2 }],
            price: 1000,
            num: 20,
          },
          {
            name: '2P',
            distance: 2,
            price: 0,
            num: 1,
            extra: true,
          },
        ].freeze

        HOME_TOKEN_TIMING = :operating_round

        TILE_LAYS = [{ lay: true, upgrade: true }, { lay: true, upgrade: :not_if_upgraded }].freeze

        SELL_AFTER = :first

        SELL_BUY_ORDER = :sell_buy

        GAME_END_CHECK = { bankrupt: :full_or, final_phase: :one_more_full_or_set }.freeze
        ELIMINATION_SCORE_STEP = 100_000
        BANKRUPTCY_ENDS_GAME_AFTER = :all_but_one
        CLOSED_CORP_TOKENS_REMOVED = false
        GAME_END_REASONS_TEXT = Base::GAME_END_REASONS_TEXT.merge(
          bankrupt: 'player is eliminated (bankruptcy or resignation)',
        ).freeze
        GAME_END_DESCRIPTION_REASON_MAP_TEXT = Base::GAME_END_DESCRIPTION_REASON_MAP_TEXT.merge(
          bankrupt: 'Elimination',
          final_phase: 'First I train was purchased',
          last_player_standing: 'Last player standing',
          all_players_eliminated: 'All players eliminated',
        ).freeze

        INVESTOR_TYPE = :investor
        INVESTOR_SYM_PREFIX = 'INV-'
        INVESTOR_NAME_PREFIX = 'Investor: '

        PERMANENT_TRAIN_COMPANY = '2PT'
        PERMANENT_TRAIN = '2P'
        TRAIN_REMOVAL_SKIPPED_RANKS = 1
        TRAIN_REMOVAL_COUNT = 2
        TRAIN_RESERVE_COMPANY = '3TR'
        CITY_PRIVATE_BONUS = 10

        OIL_FIELDS_COMPANY = 'SSSC'
        OIL_FIELDS_LOGO = '/logos/1892CT/oil-derrick.svg'
        OIL_BONUS_HEXES = %w[B21 D25 F23 M18 L15 P13 N9 N17].freeze
        OIL_BONUS = 10
        RESERVABLE_TRAINS = %w[3T 3+1].freeze
        TRAIN_PRIVATES_PHASE_COLOR = :brown
        WWI_PHASE_COLOR = :black
        WWI_PAR_TYPE = :par_1
        EXPRESS_TRAINS = %w[4E].freeze
        MULTIPLE_BUY_PRESIDENT_SHARES = 2
        AUCTION_SLOTS = 4
        BID_MULTIPLE = 5
        DIVIDEND_MULTIPLE = 10
        SHARE_AUCTION_MIN_PERCENT_OF_CMV = 150
        AUCTIONABLE_HOLDING_PERCENT = 60
        MULTIPLE_BUY_SOLD_OUT_MOVES = 2
        INVESTOR_SHARE_OPTIONS = [0, 1, 2, 3].freeze
        INVESTOR_DIVIDEND_PERCENT = 50
        PRIVATE_SET_RULES = {
          core_only: [],
          core_optional_1: [:optional_1],
          core_optional_2: [:optional_2],
        }.freeze
        RANDOM_PRIVATES_RULE = :core_random
        SINGLE_LOAN_ROUND_RULE = :single_loan_round
        NATIONALIZATION_REMOVES_TRAINS_RULE = :nationalization_removes_trains
        ALLOW_RESIGNATION_RULE = :allow_resignation
        FIX_PRIME_RATE_RULE = :fix_prime_rate
        MULTI_BIDS_RULE = :multi_bids
        ALTERNATIVE_DESTINATION_BONUS_RULE = :alternative_destination_bonus
        BANK_ROUND_PRIME_PERIOD = 'Bank Round'
        OPERATING_ROUNDS_PRIME_PERIOD = 'Operating Round set'
        REPEATED_ROUNDS = %w[Loan Stock Auction].freeze
        RANDOM_PRIVATE_COUNTS = { optional_1: 3, optional_2: 2 }.freeze
        RESERVED_SHARES = 2
        DESTINATION_BONUS_MINIMUM = 200
        DESTINATION_BONUS_CMV_MULTIPLE = 2
        LOAN_TABLE = [[5, 4], [10, 4], [15, 6], [20, 6], [30, 5], [40, 5], [50, 20]].freeze
        VOLUNTARY_LOAN_LIMITS = { yellow: 5, green: 7, brown: 8, black: 5, gray: 10 }.freeze
        PLAYER_LOAN_LIMIT = 10
        MAX_INTEREST_RATE = 70
        LOAN_MARGINS = [[1, 0], [2, 2], [3, 5], [4, 8], [5, 12], [6, 16], [7, 21], [8, 27], [9, 34], [10, 40]].freeze
        MAX_LOANS_PER_TURN = 5
        LOAN_VALUE = 100
        SHORT_TERM_LOAN_VALUE = 100
        SHORT_TERM_LOAN_STARTING_SLOTS = 2
        SHORT_TERM_LOAN_MAX_SLOTS = 2
        SHORT_TERM_LOAN_MIN_INTEREST = { yellow: 5, green: 10, brown: 10, black: 20, gray: 10 }.freeze
        BIO = 'BIO'
        BIO_STARTING_PRICE = 90

        def setup_preround
          setup_privates
        end

        def setup_privates
          @companies.reject { |company| investor?(company) }.each { |company| company.owner = @bank }
        end

        def setup
          @depot.remove_train(permanent_train)
          @reserved_train = nil
          @oil_fields_hex = nil
          @auction_items = []
          @pending_presidents_shares = []
          @pending_investor_corporation = nil
          @auctioned_items = false
          @wwi = false
          @fixed_prime_rate = nil
          @bio_last_dividend = nil
          setup_private_set
          setup_bio
          setup_destinations
        end

        def setup_private_set
          removed = removed_privates
          return if removed.empty?

          @companies.reject! do |company|
            next false unless removed.include?(company.id)

            company.close!
            true
          end
          @log << "Privates not in play: #{removed.join(', ')}"
        end

        def removed_privates
          groups = self.class::OPTIONAL_PRIVATE_GROUPS
          if @optional_rules.include?(self.class::RANDOM_PRIVATES_RULE)
            return self.class::RANDOM_PRIVATE_COUNTS.flat_map { |group, count| groups[group].sort_by { rand }.drop(count) }
          end

          rule = self.class::PRIVATE_SET_RULES.keys.find { |sym| @optional_rules.include?(sym) }
          return [] unless rule

          groups.reject { |group, _| self.class::PRIVATE_SET_RULES[rule].include?(group) }.values.flatten
        end

        def setup_destinations
          @reached_destinations = {}
          @reserved_destination_tokens = {}
          corporations.each do |corporation|
            hex_ids = destinations(corporation)
            next if hex_ids.empty?

            @reserved_destination_tokens[corporation.id] = corporation.tokens.pop if alternative_destination_bonus?
            hex_ids.each do |hex_id|
              hex_by_id(hex_id).tile.icons << Part::Icon.new(destination_icon(corporation),
                                                             destination_icon_name(corporation),
                                                             loc: destination_icon_location(corporation, hex_id))
            end
          end
        end

        def destination_icon(corporation)
          "1892CT/#{destination_icon_name(corporation)}"
        end

        def destination_icon_name(corporation)
          "#{corporation.id}_destination"
        end

        def destination_icon_location(corporation, hex_id)
          self.class::DESTINATION_ICON_LOCATIONS.dig(hex_id, corporation.id)
        end

        def setup_bio
          @loan_pool = Array.new(bio_loan_count) { |id| Loan.new(id, loan_value) }
          bio.ipoed = true
          bio.capitalization = :full
          par_corporation(bio, @stock_market.market.first.find { |sp| sp.price == self.class::BIO_STARTING_PRICE })
        end

        def corporation_opts
          { always_market_price: true }
        end

        def bio
          @bio ||= corporation_by_id(self.class::BIO)
        end

        def permanent_train_company
          @permanent_train_company ||= company_by_id(self.class::PERMANENT_TRAIN_COMPANY)
        end

        def permanent_train
          @permanent_train ||= @depot.trains.find { |train| train.name == self.class::PERMANENT_TRAIN }
        end

        def train_reserve_company
          @train_reserve_company ||= company_by_id(self.class::TRAIN_RESERVE_COMPANY)
        end

        def train_privates_phase?
          @phase.tiles.include?(self.class::TRAIN_PRIVATES_PHASE_COLOR)
        end

        def companies_to_payout(ignore: [])
          super.reject { |company| company.owner == @bank }
        end

        def after_buy_company(player, company, price)
          super
          reserve_train! if company == train_reserve_company && !@reserved_train
          build_fixed_purchase_tile!(company) if company.meta[:fixed_purchase_build]
          fund_silent_partner!(player, company)
        end

        def after_sell_company(buyer, company, _price, _seller)
          return unless buyer.corporation?

          convert_permanent_train! if company == permanent_train_company && train_privates_phase?
          return unless company == train_reserve_company

          if reserved_train_available?
            deliver_reserved_train!(buyer)
          else
            @log << "#{buyer.name} holds the reserved #{@reserved_train.name} train until its phase arrives"
          end
        end

        def after_phase_change(_name)
          return unless @phase

          expire_unsold_silent_partners! if silent_partners?
          void_resignation_requests! if game_end_check_final_phase?
          declare_wwi! if wwi_phase?
          grey_phase_wwi! if wwi? && !wwi_phase?
          deliver_reserved_train!(train_reserve_company.owner) if reserved_train_due?
          return unless train_privates_phase?

          convert_permanent_train! if !permanent_train_company.closed? && permanent_train_company.owner&.corporation?
          close_train_reserve! if !train_reserve_company.closed? && train_reserve_company.owner == @bank
        end

        def rust_trains!(train, entity)
          super
          close_train_reserve! if @reserved_train&.rusted
        end

        def reserve_train!
          name = self.class::RESERVABLE_TRAINS.find { |n| @depot.upcoming.any? { |train| train.name == n } }
          return unless name

          @reserved_train = @depot.upcoming.find { |train| train.name == name }
          @depot.remove_train(@reserved_train)
          @log << "#{train_reserve_company.name} reserves a #{name} train"
        end

        def reserved_train_available?
          return true unless @reserved_train

          phase = @phase.phases.find { |p| p[:on] == @reserved_train.name }
          !phase || @phase.available?(phase[:name])
        end

        def reserved_train_due?
          !train_reserve_company.closed? && train_reserve_company.owner&.corporation? && reserved_train_available?
        end

        def deliver_reserved_train!(corporation)
          train = @reserved_train
          close_train_reserve!
          return unless train

          buy_train(corporation, train, :free)
          @log << "#{corporation.name} receives the reserved #{train.name} train"
        end

        def close_train_reserve!
          @reserved_train = nil
          train_reserve_company.close!
          @log << "#{train_reserve_company.name} closes"
        end

        def convert_permanent_train!
          corporation = permanent_train_company.owner
          permanent_train_company.close!
          buy_train(corporation, permanent_train, :free)
          permanent_train.buyable = false
          @log << "#{permanent_train_company.name} becomes a permanent #{permanent_train.name} train "\
                  "for #{corporation.name}"
        end

        def city_private_bonus
          self.class::CITY_PRIVATE_BONUS
        end

        def purchase_build_company?(company)
          company.meta.include?(:purchase_build_refund)
        end

        def pending_purchase_build_company
          companies.find { |company| purchase_build_company?(company) && !company.closed? && company.owner&.player? }
        end

        def bridge_crosses_canal?(hex, tile)
          crossing = self.class::CANAL_CROSSINGS[hex.id]
          return true unless crossing

          exits = tile.exits
          exits.intersect?(crossing[:west]) && exits.intersect?(crossing[:east])
        end

        def upgrades_to?(from, to, special = false, selected_company: nil)
          return false if reserved_purchase_build_tile?(to, selected_company)
          return false if loses_city_slots?(from, to)

          super
        end

        def loses_city_slots?(from, to)
          to.cities.sum(&:slots) < from.cities.sum(&:slots)
        end

        def reserved_purchase_build_tile?(tile, selected_company)
          company = oil_fields_company
          return false if !company || company == selected_company || company.closed?

          oil_fields_tile_names.include?(tile.name) && tiles.count { |t| t.name == tile.name } <= 1
        end

        def oil_fields_company
          @oil_fields_company ||= company_by_id(self.class::OIL_FIELDS_COMPANY)
        end

        def oil_fields_tile_names
          @oil_fields_tile_names ||= oil_fields_company.all_abilities.select { |a| a.type == :tile_lay }.flat_map(&:tiles)
        end

        def build_fixed_purchase_tile!(company)
          bridge = company.meta[:fixed_purchase_build]
          hex = hex_by_id(bridge[:hex])
          tile = tiles.find { |t| t.name == bridge[:tile] }
          tile.rotate!(bridge[:rotation])
          update_tile_lists(tile, hex.tile)
          hex.lay(tile)
          @graph.clear
          @log << "#{company.name} builds a bridge (tile ##{tile.name}) on #{hex.location_name} (#{hex.id})"
          complete_purchase_build!(company, hex)
        end

        def complete_purchase_build!(company, hex)
          place_oil_fields_token!(hex) if company.id == self.class::OIL_FIELDS_COMPANY
          refund_purchase_build!(company)
          company.close!
          @log << "#{company.name} closes"
        end

        def refund_purchase_build!(company)
          owner = company.owner
          refund = company.meta[:purchase_build_refund]
          return unless refund.positive?

          @bank.spend(refund, owner)
          @log << "#{owner.name} receives #{format_currency(refund)} from #{company.name}"
        end

        def place_oil_fields_token!(hex)
          logo = self.class::OIL_FIELDS_LOGO
          token = Token.new(nil, price: 0, logo: logo, simple_logo: logo, type: :neutral)
          hex.tile.cities.first.exchange_token(token)
          @oil_fields_hex = hex
          @graph.clear
          @log << "Oil Fields token is placed on #{hex.location_name} (#{hex.id})"
        end

        def pay_city_privates!(routes)
          companies.each do |company|
            next unless (hex_id = company.meta[:city_private_hex])

            owner = company.owner
            next if !owner || owner == @bank || company.closed?

            trains = routes.count { |route| route.stops.any? { |stop| stop.hex.id == hex_id } }
            next if trains.zero?

            amount = trains * city_private_bonus
            @bank.spend(amount, owner)
            @log << "#{owner.name} receives #{format_currency(amount)} from #{company.name} "\
                    "(#{trains} train#{'s' unless trains == 1} from #{hex_by_id(hex_id).location_name})"
          end
        end

        def revenue_for(route, stops)
          oil = @computing_stops ? candidate_oil_bonus(route, stops) : oil_bonus(route)
          super + hex_bonus_revenue(route, stops) + express_end_revenue(route) + oil
        end

        def compute_stops(route, train = nil)
          computing = @computing_stops
          @computing_stops = true
          super
        ensure
          @computing_stops = computing
        end

        def revenue_str(route)
          bonus = oil_bonus(route)
          bonus.positive? ? "#{super} + Oil #{format_currency(bonus)}" : super
        end

        def destinations(corporation)
          self.class::DESTINATIONS[corporation.id] || []
        end

        def reached_destinations(corporation)
          @reached_destinations[corporation.id] ||= []
        end

        def destination_reached?(corporation, hex_id)
          reached_destinations(corporation).include?(hex_id)
        end

        def all_destinations_reached?(corporation)
          destinations(corporation).all? { |hex_id| destination_reached?(corporation, hex_id) }
        end

        def reach_destinations!(routes)
          return if routes.empty?

          corporation = routes.first.corporation
          stop_hex_ids = home_route_set(routes).flat_map { |route| route.stops.map { |stop| stop.hex.id } }
          reached = destinations(corporation).select do |hex_id|
            stop_hex_ids.include?(hex_id) && !destination_reached?(corporation, hex_id)
          end
          return if reached.empty?

          reached.each { |hex_id| reach_destination!(corporation, hex_id) }
          return unless all_destinations_reached?(corporation)

          if alternative_destination_bonus?
            pay_destination_bonus!(corporation)
          else
            release_reserved_shares!(corporation)
          end
        end

        def reach_destination!(corporation, hex_id)
          reached_destinations(corporation) << hex_id
          @log << "#{corporation.name} reaches its destination #{hex_by_id(hex_id).location_name} (#{hex_id})"
          release_destination_token!(corporation)
        end

        def release_destination_token!(corporation)
          token = @reserved_destination_tokens.delete(corporation.id)
          return unless token

          corporation.tokens << token
          @log << "#{corporation.name} unlocks its #{format_currency(token.price)} station token"
        end

        def pay_destination_bonus!(corporation)
          cmv_bonus = corporation.share_price.price * self.class::DESTINATION_BONUS_CMV_MULTIPLE
          bonus = [self.class::DESTINATION_BONUS_MINIMUM, cmv_bonus].max
          @bank.spend(bonus, corporation)
          @log << "#{corporation.name} receives #{format_currency(bonus)} in its Treasury for reaching both destinations"
        end

        def reserved_share_count
          alternative_destination_bonus? ? 0 : self.class::RESERVED_SHARES
        end

        def reserve_shares!(corporation)
          count = reserved_share_count
          return if count.zero?

          shares = available_treasury_shares(corporation).first(count)
          shares.each { |share| share.buyable = false }
          @log << "#{shares.size} shares of #{corporation.name} are reserved until both its destinations are reached"
        end

        def available_treasury_shares(corporation)
          corporation.shares_of(corporation).select { |share| share.buyable && !share.president }
        end

        def release_reserved_shares!(corporation)
          shares = corporation.reserved_shares
          return if shares.empty?

          amount = shares.sum { |share| share.num_shares * corporation.share_price.price }
          shares.each { |share| share.buyable = true }
          @share_pool.transfer_shares(ShareBundle.new(shares), @share_pool, spender: @bank, receiver: corporation,
                                                                            price: amount, allow_president_change: false)
          @log << "#{corporation.name}'s #{shares.size} reserved shares are placed in the Bank Pool; "\
                  "#{corporation.name} receives #{format_currency(amount)}"
        end

        def destination_status(corporation, hex_id)
          name = "#{hex_by_id(hex_id).location_name} (#{hex_id})"
          destination_reached?(corporation, hex_id) ? "✓ #{name}" : name
        end

        def status_array(corporation)
          rows = []
          rows << ["Investor holds #{investor_holding_str(corporation)}"] if investor_shares(corporation).positive?
          unless destinations(corporation).empty?
            rows << ['Destinations:']
            rows.concat(destinations(corporation).map { |hex_id| [destination_status(corporation, hex_id)] })
          end
          if (token = @reserved_destination_tokens[corporation.id])
            rows << ["#{format_currency(token.price)} station token reserved until the first destination"]
          end
          rows unless rows.empty?
        end

        def oil_bonus(route)
          routes = route.routes.empty? ? [route] : route.routes
          route_set = oil_route_set(routes)
          return 0 unless route_set.first == route

          corporation = route.corporation
          route_set.flat_map(&:stops).uniq { |stop| stop.hex.id }.sum { |stop| oil_stop_bonus(corporation, stop) }
        end

        def candidate_oil_bonus(route, stops)
          return 0 if !@oil_fields_hex || stops.none? { |stop| stop.hex == @oil_fields_hex }

          stops.uniq { |stop| stop.hex.id }.sum { |stop| oil_stop_bonus(route.corporation, stop) }
        end

        def oil_route_set(routes)
          return [] unless @oil_fields_hex

          linked_route_set(routes) { |route| route.stops.any? { |stop| stop.hex == @oil_fields_hex } }
        end

        def home_route_set(routes)
          home = home_station(routes.first.corporation)
          return [] unless home

          linked_route_set(routes) { |route| route.visited_stops.include?(home) }
        end

        def linked_route_set(routes, &seed)
          route_set = routes.select(&seed)
          rest = routes - route_set
          until (joined = rest.select { |route| route_set.any? { |member| routes_share_stop?(member, route) } }).empty?
            route_set.concat(joined)
            rest -= joined
          end
          route_set
        end

        def routes_share_stop?(route, other)
          route.stops.reject(&:offboard?).intersect?(other.stops)
        end

        def oil_stop_bonus(corporation, stop)
          matches = [stop.tokened_by?(corporation), self.class::OIL_BONUS_HEXES.include?(stop.hex.id)]
          matches.count(true) * self.class::OIL_BONUS
        end

        def express_train?(train)
          self.class::EXPRESS_TRAINS.include?(train.name)
        end

        def express_end?(stop)
          stop.city? || stop.offboard?
        end

        def check_distance(route, visits, train = nil)
          super
          train ||= route.train
          return if !express_train?(train) || visits.empty?
          return if express_end?(visits.first) && express_end?(visits.last)

          raise GameError, "#{train.name} train route must start and end in a city or offboard"
        end

        def check_run_routes(routes)
          return if routes.empty?

          home = home_station(routes.first.corporation)
          return if !home || routes.any? { |route| route.visited_stops.include?(home) }

          raise GameError, 'At least one train must run to or through the home station'
        end

        def home_station(corporation)
          corporation.tokens.first&.city
        end

        def submit_revenue_str(routes, show_subsidy)
          check_run_routes(routes)
          super
        end

        def train_help(entity, runnable_trains, routes)
          help = super
          return help unless home_route_missing?(routes)

          help + ["At least one train must run to or through the home station (#{home_station(entity).hex.id}). "\
                  'To search for routes again, press Clear All, then Auto.']
        end

        def home_route_missing?(routes)
          check_run_routes(routes.reject { |route| route.chains.empty? })
          false
        rescue GameError
          true
        end

        def express_end_revenue(route)
          return 0 unless express_train?(route.train)

          visits = route.visited_stops
          return 0 if visits.size < 2

          visits.first.route_revenue(route.phase, route.train) + visits.last.route_revenue(route.phase, route.train)
        end

        def hex_bonus_revenue(route, stops)
          hex_ids = stops.map { |stop| stop.hex.id }.uniq
          route.corporation.companies.sum do |company|
            ability = abilities(company, :hex_bonus)
            ability ? hex_ids.count { |id| ability.hexes.include?(id) } * ability.amount : 0
          end
        end

        def game_companies
          companies = super + investor_companies
          silent_partners? ? companies + self.class::SILENT_PARTNER_COMPANIES : companies
        end

        def investor_companies
          game_corporations.reject { |corporation| corporation[:sym] == self.class::BIO }.map do |corporation|
            {
              sym: "#{self.class::INVESTOR_SYM_PREFIX}#{corporation[:sym]}",
              name: "#{self.class::INVESTOR_NAME_PREFIX}#{corporation[:name]}",
              value: 0,
              type: self.class::INVESTOR_TYPE,
              meta: { corporation: corporation[:sym] },
            }
          end
        end

        def investor?(company)
          company.type == self.class::INVESTOR_TYPE
        end

        def investor_corporation(company)
          corporation_by_id(company.meta[:corporation])
        end

        def company_available?(company)
          investor?(company) || phase_color_available?(company.type)
        end

        def corporation_available?(corporation)
          corporation == bio || phase_color_available?(corporation.type)
        end

        def phase_color_available?(color)
          @phase.tiles.include?(color)
        end

        def can_par?(corporation, parrer)
          corporation_available?(corporation) && super
        end

        def buyable_bank_owned_companies
          super.select { |company| company_available?(company) }
        end

        def status_str(corporation)
          auction_bid_str(corporation) || upcoming_corporation_str(corporation)
        end

        def company_status_str(company)
          auction_bid_str(company) || investor_status_str(company) || upcoming_status_str(company)
        end

        def investor_status_str(company)
          return unless investor?(company)

          corporation = investor_corporation(company)
          "Holds #{investor_holding_str(corporation)} of #{corporation.name}" if investor_shares(corporation).positive?
        end

        def investor_shares(corporation)
          investor_company(corporation)&.num_shares_of(corporation) || 0
        end

        def investor_holding_str(corporation)
          count = investor_shares(corporation)
          "#{count} share#{'s' unless count == 1} (#{investor_percent(corporation)}%)"
        end

        def upcoming_status_str(company)
          return if company.owner != @bank || company_available?(company)

          available_in_str(company.type)
        end

        def upcoming_corporation_str(corporation)
          return if corporation.ipoed || corporation_available?(corporation)

          available_in_str(corporation.type)
        end

        def available_in_str(color)
          "Available in #{availability_label(color)}"
        end

        def availability_label(color)
          phase = @phase.phases.find { |p| p[:tiles].include?(color) }
          "#{color.to_s.capitalize} (phase #{phase[:name]})"
        end

        def upcoming_colors
          @phase.phases.flat_map { |p| p[:tiles] }.uniq - @phase.tiles
        end

        def timeline
          upcoming_colors.filter_map do |color|
            corporations = @corporations.select { |c| c.type == color && !c.ipoed }.map(&:id)
            privates = @companies.select { |c| c.type == color && c.owner == @bank }.map(&:id)
            next if corporations.empty? && privates.empty?

            parts = []
            parts << "Corporations: #{corporations.join(', ')}" unless corporations.empty?
            parts << "Privates: #{privates.join(', ')}" unless privates.empty?
            "#{availability_label(color)}: #{parts.join('. ')}"
          end
        end

        def investor_company(corporation)
          @companies.find { |company| investor?(company) && investor_corporation(company) == corporation }
        end

        def investor_share_options(corporation)
          treasury_shares = available_treasury_shares(corporation).size
          self.class::INVESTOR_SHARE_OPTIONS.select { |num_shares| num_shares <= treasury_shares }
        end

        def start_investor!(corporation, num_shares)
          @pending_investor_corporation = nil
          return @log << "#{corporation.owner.name} starts #{corporation.name} without an Investor Private" if num_shares.zero?

          company = investor_company(corporation)
          shares = available_treasury_shares(corporation).first(num_shares)
          amount = corporation.share_price.price * num_shares
          @share_pool.transfer_shares(ShareBundle.new(shares), company)
          @bank.spend(amount, corporation)
          company.owner = @bank
          @log << "#{company.name} starts in the Bank Pool with #{num_shares * shares.first.percent}% of "\
                  "#{corporation.name}; #{corporation.name} receives #{format_currency(amount)}"
        end

        def pay_investor_dividend!(corporation, per_share)
          company = investor_company(corporation)
          return if !company || company.closed?

          owner = company.owner
          return if !owner || owner == @bank

          paid = (company.num_shares_of(corporation, ceil: false) * per_share).ceil
          amount = round_down_to_dividend_multiple(paid * self.class::INVESTOR_DIVIDEND_PERCENT / 100.0)
          return unless amount.positive?

          @bank.spend(amount, owner)
          @log << "#{owner.name} receives #{format_currency(amount)} from #{company.name} "\
                  "(#{self.class::INVESTOR_DIVIDEND_PERCENT}% of #{format_currency(paid)})"
        end

        def multiple_buy_president_shares
          self.class::MULTIPLE_BUY_PRESIDENT_SHARES
        end

        def move_sold_out_corporations!
          @corporations.select { |c| (c.floated? || c == bio) && c.share_price && sold_out?(c) && sold_out_increase?(c) }
            .sort.each do |corporation|
              old_price = corporation.share_price
              sold_out_stock_movement(corporation)
              log_share_price(corporation, old_price)
            end
        end

        def sold_out_stock_movement(corporation)
          moves = corporation.share_price.buy_multiple? ? self.class::MULTIPLE_BUY_SOLD_OUT_MOVES : 1
          @log << "#{corporation.name} is sold out and moves up #{moves == 1 ? 'once' : "#{moves} times"}"
          moves.times { @stock_market.move_up(corporation) }
        end

        def redeemable_shares(entity)
          return [] unless entity.corporation?

          bundles_for_corporation(share_pool, entity).select do |bundle|
            bundle.num_shares == 1 && entity.cash >= bundle.price
          end
        end

        def loan_table
          self.class::LOAN_TABLE
        end

        def bio_loan_count
          loan_table.sum(&:last)
        end

        def bio_loans_taken
          bio_loan_count - @loan_pool.size
        end

        def loan_value(_entity = nil)
          self.class::LOAN_VALUE
        end

        def prime_rate_index
          remaining = bio_loans_taken
          loan_table.index { |bucket| (remaining -= bucket.last) <= 0 } || (loan_table.size - 1)
        end

        def prime_rate
          loan_table[prime_rate_index].first
        end

        def interest_prime_rate
          @fixed_prime_rate || current_interest_prime_rate
        end

        def current_interest_prime_rate
          return prime_rate unless wwi?

          loan_table[[prime_rate_index + 1, loan_table.size - 1].min].first
        end

        def forecast_interest_prime_rate
          @round.is_a?(G1892CT::Round::Bank) ? interest_prime_rate : current_interest_prime_rate
        end

        def fix_prime_rate!(period)
          return unless fix_prime_rate?

          @fixed_prime_rate = current_interest_prime_rate
          @fixed_prime_period = period
          wwi_note = wwi? ? " (WWI: Prime one step up from #{prime_rate}%)" : ''
          @log << "Prime Rate fixed for this #{period}: #{@fixed_prime_rate}%#{wwi_note}"
        end

        def release_fixed_prime_rate!
          @fixed_prime_rate = nil
          @fixed_prime_period = nil
        end

        def log_fixed_prime_rate_kept
          return unless @fixed_prime_rate

          @log << "The Prime Rate stays fixed at #{@fixed_prime_rate}% for this #{@fixed_prime_period}"
        end

        def log_prime_rate_change(old_prime)
          return if prime_rate == old_prime

          @log << "Prime rate #{rate_change(old_prime, prime_rate)}"
          log_fixed_prime_rate_kept
        end

        def wwi?
          @wwi
        end

        def wwi_phase?
          @phase.tiles.last == self.class::WWI_PHASE_COLOR
        end

        def wwi_par_available?
          @phase.tiles.include?(self.class::WWI_PHASE_COLOR)
        end

        def available_par_prices
          @stock_market.par_prices.reject do |share_price|
            share_price.type == self.class::WWI_PAR_TYPE && !wwi_par_available?
          end
        end

        def declare_wwi!
          @wwi = true
          @wwi_turn = @turn
          @log << '-- WWI: the BIO CMV moves one step left; until the war is over, interest is charged at '\
                  'Prime one step up, no Loan Round is played and new Corps start without an Investor Private --'
          move_bio_price!(:left, 1)
          log_fixed_prime_rate_kept
        end

        def grey_phase_wwi!
          return if @wwi_until_operating_rounds
          return end_wwi! unless @turn == @wwi_turn

          @wwi_until_operating_rounds = true
          @log << 'WWI: the Grey phase started in the same Operating Round set as the Black phase, '\
                  'so the war lasts until the next Operating Round set'
        end

        def start_wwi_bank_round!
          @log << "WWI: interest is charged at #{interest_prime_rate}% instead of the #{prime_rate}% Prime"
        end

        def end_wwi!
          return unless wwi?

          @wwi = false
          @log << "-- WWI: the war is over; interest is charged at the #{prime_rate}% Prime, Loan Rounds resume "\
                  'and new Corps may start with an Investor Private --'
          log_fixed_prime_rate_kept
        end

        def prime_rate_status
          return wwi_status unless @fixed_prime_rate

          status = "Interest is charged at the #{@fixed_prime_rate}% Prime Rate fixed for this #{@fixed_prime_period}"
          wwi? ? "WWI: #{status} (Prime one step up)." : "#{status}."
        end

        def wwi_status
          return unless wwi?

          "WWI: interest is charged at #{interest_prime_rate}% (Prime one step up from #{prime_rate}%)."
        end

        def banque_imperiale_ottomane_notice
          'WWI' if wwi?
        end

        def prime_rate_changes
          index = prime_rate_index
          changes = []

          if index.positive?
            repaid = bio_loans_taken - loan_table.first(index).sum(&:last)
            changes << [:repaid, repaid, loan_table[index - 1].first]
          end
          if index < loan_table.size - 1
            taken = loan_table.first(index + 1).sum(&:last) - bio_loans_taken + 1
            changes << [:taken, taken, loan_table[index + 1].first]
          end

          changes
        end

        def loan_table_rows
          bucket_end = 0
          loan_table.map do |bucket|
            rate, size = bucket
            bucket_end += size
            [rate, (bucket_end - bio_loans_taken).clamp(0, size), size]
          end
        end

        def voluntary_loan_limit
          phase_loan_limits[@phase.tiles.last]
        end

        def phase_loan_limits
          self.class::VOLUNTARY_LOAN_LIMITS.transform_values { |limit| [limit, player_loan_limit].min }
        end

        def player_loan_limit
          self.class::PLAYER_LOAN_LIMIT
        end

        def loan_margins
          self.class::LOAN_MARGINS
        end

        def loan_margin(loan_count)
          tier = loan_margins.reverse.find { |margin_tier| loan_count >= margin_tier.first }
          tier ? tier.last : 0
        end

        def player_loan_margin(player)
          loan_margin(player.loans.size)
        end

        def max_interest_rate
          self.class::MAX_INTEREST_RATE
        end

        def interest_rate_capped?(player)
          interest_prime_rate + player_loan_margin(player) > max_interest_rate
        end

        def player_interest_rate(player, prime = interest_prime_rate)
          [prime + player_loan_margin(player), max_interest_rate].min
        end

        def loan_margin_rows
          loan_margins.map.with_index do |tier, index|
            next_tier = loan_margins[index + 1]
            [tier.first, next_tier && (next_tier.first - 1), tier.last]
          end
        end

        def max_loans_per_turn(player)
          [[self.class::MAX_LOANS_PER_TURN, @loan_pool.size, voluntary_loan_limit - player.loans.size].min, 0].max
        end

        def take_loans!(player, count)
          old_prime = prime_rate
          old_margin = player_loan_margin(player)
          taken = @loan_pool.pop(count)
          player.loans.concat(taken)
          amount = taken.sum(&:amount)
          @bank.spend(amount, player)
          @log << "#{player.name} takes #{count} loan#{'s' unless count == 1} from the #{bio.name} "\
                  "and receives #{format_currency(amount)}"
          log_loan_rate_changes(player, old_prime, old_margin)
        end

        def log_loan_rate_changes(player, old_prime, old_margin)
          new_margin = player_loan_margin(player)
          log_prime_rate_change(old_prime)
          @log << "#{player.name}'s margin #{rate_change(old_margin, new_margin)}" if new_margin != old_margin
        end

        def rate_change(old_rate, new_rate)
          "#{new_rate > old_rate ? 'rises' : 'falls'} from #{old_rate}% to #{new_rate}%"
        end

        def can_take_emergency_loan?(player)
          !@loan_pool.empty? && player.loans.size < player_loan_limit
        end

        def player_interest_owed(player, prime = interest_prime_rate)
          rate = player_interest_rate(player, prime)
          player.loans.sum { |loan| (loan.amount * rate / 100.0).floor }
        end

        def bio_projected_interest
          prime = forecast_interest_prime_rate
          remaining_players.sum { |player| player_interest_owed(player, prime) + short_term_loan_interest(player) }
        end

        def interest_description(player)
          count = player.loans.size
          description = "#{count} loan#{'s' unless count == 1} at #{interest_prime_rate}%+#{player_loan_margin(player)}%"
          interest_rate_capped?(player) ? "#{description}, capped at #{max_interest_rate}%" : description
        end

        def pay_interest!(player, amount)
          player.spend(amount, bio)
          @log << "#{player.name} pays #{format_currency(amount)} interest to the #{bio.name}"
        end

        def bio_dividend
          round_down_to_dividend_multiple(bio.cash / 2.0)
        end

        def pay_bio_dividend!
          collected = bio.cash
          dividend = bio_dividend
          @bio_last_dividend = dividend
          @log << "#{bio.name} collected #{format_currency(collected)} interest and pays a dividend of "\
                  "#{format_currency(dividend)} (#{format_currency((dividend / 10.0).floor)} per share)"
          bio.player_share_holders.each do |holder, percent|
            amount = (dividend * percent / 100.0).floor
            next unless amount.positive?

            bio.spend(amount, holder)
            @log << "#{holder.name} receives #{format_currency(amount)}"
          end
          if bio.cash.positive?
            @log << "#{bio.name} returns #{format_currency(bio.cash)} to #{@bank.name}"
            bio.spend(bio.cash, @bank)
          end
          move_bio!(collected)
          release_fixed_prime_rate!
          end_final_bank_round!
        end

        def end_final_bank_round!
          return end_game!(elimination_end_reason) if bankruptcy_limit_reached?

          reason, = game_end_check
          end_game!(reason) if reason && @turn == @final_turn
        end

        def result
          survivors = remaining_players.each_with_index.sort_by { |player, index| [-player_value(player), index] }
          survivors.to_h { |player, _index| [player.id, player_value(player)] }
            .merge(eliminated_players.reverse.to_h { |player| [player.id, elimination_scores[player]] })
        end

        def repay_loans!(player, count)
          old_prime = prime_rate
          old_margin = player_loan_margin(player)
          repaid = player.loans.pop(count)
          amount = repaid.sum(&:amount)
          player.spend(amount, @bank)
          @loan_pool.concat(repaid)
          @log << "#{player.name} repays #{count} loan#{'s' unless count == 1} to the #{bio.name} "\
                  "for #{format_currency(amount)}"
          log_loan_rate_changes(player, old_prime, old_margin)
        end

        def player_value(player)
          score = super - player.loans.sum(&:amount)
          return score if !@finished || !silent_partners?

          score - silent_partner_deduction(player, score)
        end

        def can_dump_bundle?(seller, bundle)
          bundle.corporation == bio || bundle.can_dump?(seller)
        end

        def check_sale_timing?(entity, bundle)
          @round.is_a?(G1892CT::Round::Bank) || super
        end

        def bio_price_change(interest)
          price = bio.share_price.price
          return [:left, 1] if interest < price / 2.0
          return [:right, 2] if interest >= price * 2
          return [:right, 1] if interest >= price

          [nil, 0]
        end

        def move_bio!(interest)
          move_bio_price!(*bio_price_change(interest))
        end

        def move_bio_price!(direction, times)
          old_price = bio.share_price
          times.times { direction == :right ? @stock_market.move_right(bio) : @stock_market.move_left(bio) }
          log_share_price(bio, old_price)
        end

        def sold_out?(corporation)
          corporation.player_share_holders.values.sum + corporation.percent_in_reserved +
            investor_percent(corporation) == 100
        end

        def investor_percent(corporation)
          investor_company(corporation)&.percent_of(corporation) || 0
        end

        def corporation_view(corporation)
          'G1892CT::BanqueImperialeOttomane' if corporation == bio
        end

        def round_view(round)
          'G1892CT::RoundView' unless round.is_a?(Engine::Round::Operating)
        end

        def ipo_name(_entity = nil)
          'Treasury'
        end

        def ipo_reserved_name(_entity = nil)
          'Reserved'
        end

        def corporation_show_individual_reserved_shares?(_corporation = nil)
          false
        end

        def market_share_limit(corporation = nil)
          corporation == bio ? 100 : super
        end

        def sell_shares_and_change_price(bundle, allow_president_change: true, swap: nil, movement: nil)
          return sell_shares_to_bio!(bundle) if bundle.corporation == bio

          super
        end

        def sell_shares_to_bio!(bundle)
          seller = bundle.owner
          price = bundle.price
          old_price = bio.share_price
          @log << "#{seller.name} sells #{bundle.percent}% of #{bio.name} to the #{ipo_name(bio)} "\
                  "and receives #{format_currency(price)}"
          @share_pool.transfer_shares(bundle, bio, spender: @bank, receiver: seller, price: price,
                                                   allow_president_change: false)
          bundle.num_shares.times { @stock_market.move_down(bio) }
          log_share_price(bio, old_price)
        end

        def stock_round_corporations
          sorted_corporations.reject(&:closed?).select { |c| c.ipoed || corporation_available?(c) }
        end

        def player_card_extra_rows(player)
          prime = forecast_interest_prime_rate
          rows = [
            ["OT Loans #{player.loans.size}/#{voluntary_loan_limit}",
             "#{player_interest_rate(player, prime)}% #{format_currency(player_interest_owed(player, prime))}"],
            ["ST Loans #{player.short_term_loans}", format_currency(player.short_term_return)],
          ]
          status = resignation_status(player)
          rows << [status, ''] if status
          rows
        end

        def new_stock_round
          round_num = next_repeated_round_num('Stock')
          @log << "-- #{round_description('Stock', round_num)} --"
          @round_counter += 1
          stock_round(round_num)
        end

        def stock_round(round_num = 1)
          G1892CT::Round::Stock.new(self, [
            Engine::Step::DiscardTrain,
            Engine::Step::Exchange,
            Engine::Step::SpecialTrack,
            G1892CT::Step::BuySellParShares,
          ], round_num: round_num)
        end

        def repeated_round?(name)
          self.class::REPEATED_ROUNDS.include?(name)
        end

        def next_repeated_round_num(name)
          @repeated_round_nums = Hash.new(0) unless @repeated_round_turn == @turn
          @repeated_round_turn = @turn
          @repeated_round_nums[name] += 1
        end

        def round_description(name, round_number = nil)
          return super unless repeated_round?(name)

          "#{name} Round #{@turn}.#{round_number || @round.round_num}"
        end

        def store_player_info
          return unless @round.show_in_history?

          @players.each do |p|
            p.history << G1892CT::PlayerInfo.new(@round.class.short_name, turn, @round.round_num, player_value(p))
          end
        end

        def init_round
          new_loan_round
        end

        def single_loan_round?
          @optional_rules.include?(self.class::SINGLE_LOAN_ROUND_RULE)
        end

        def nationalization_removes_trains?
          @optional_rules.include?(self.class::NATIONALIZATION_REMOVES_TRAINS_RULE)
        end

        def allow_resignation?
          @optional_rules.include?(self.class::ALLOW_RESIGNATION_RULE)
        end

        def fix_prime_rate?
          @optional_rules.include?(self.class::FIX_PRIME_RATE_RULE)
        end

        def multi_bids?
          @optional_rules.include?(self.class::MULTI_BIDS_RULE)
        end

        def alternative_destination_bonus?
          @optional_rules.include?(self.class::ALTERNATIVE_DESTINATION_BONUS_RULE)
        end

        def new_loan_round
          if wwi?
            @log << 'WWI: no Loan Round during the war'
            return new_stock_round
          end

          round_num = next_repeated_round_num('Loan')
          @log << "-- #{round_description('Loan', round_num)} --"
          @round_counter += 1
          loan_round(round_num)
        end

        def loan_round(round_num = 1)
          G1892CT::Round::Loan.new(self, [G1892CT::Step::TakeLoans], round_num: round_num)
        end

        def new_auction_round
          round_num = next_repeated_round_num('Auction')
          @log << "-- #{round_description('Auction', round_num)} --"
          @round_counter += 1
          auction_round(round_num)
        end

        def auction_round(round_num = 1)
          G1892CT::Round::Auction.new(self, [
            multi_bids? ? G1892CT::Step::MultiBid : G1892CT::Step::AuctionBid,
            G1892CT::Step::PurchaseBuild,
            G1892CT::Step::InvestorSize,
            G1892CT::Step::AuctionPar,
          ], round_num: round_num)
        end

        def new_bank_round
          @log << "-- #{round_description('Bank', 1)} --"
          @round_counter += 1
          fix_prime_rate!(self.class::BANK_ROUND_PRIME_PERIOD)
          resign_requested_players!
          start_wwi_bank_round! if wwi? && !fix_prime_rate?
          bank_round
        end

        def round_end
          G1892CT::Round::Bank
        end

        def final_or_in_set?(round)
          round.is_a?(G1892CT::Round::Bank)
        end

        def game_ending_description
          reason, after = @finished ? @game_end_reason : game_end_check
          return unless reason

          text = self.class::GAME_END_DESCRIPTION_REASON_MAP_TEXT[reason]
          return text if @finished

          "#{text} : Game ends after the BIO dividend of BR #{after == :full_or ? @turn : @final_turn}"
        end

        def bank_round
          G1892CT::Round::Bank.new(self, [G1892CT::Step::CollectInterest, G1892CT::Step::RepayLoans])
        end

        def next_round!
          @round =
            case @round
            when G1892CT::Round::Loan
              reorder_players(:after_last_to_act) if @round.last_to_act
              new_stock_round
            when G1892CT::Round::Bank
              refill_short_term_loan_slots!
              @turn += 1
              new_loan_round
            when Engine::Round::Stock
              reorder_players
              new_auction_round
            when G1892CT::Round::Auction
              if @auctioned_items && single_loan_round?
                @log << 'Items were auctioned in the Auction Round => Stock Round'
                new_stock_round
              elsif @auctioned_items
                @log << 'Items were auctioned in the Auction Round => Loan Round'
                new_loan_round
              else
                @log << 'No items were auctioned in the Auction Round => Operating Rounds'
                move_sold_out_corporations!
                end_wwi! unless wwi_phase?
                fix_prime_rate!(self.class::OPERATING_ROUNDS_PRIME_PERIOD)
                @operating_rounds = @phase.operating_rounds
                new_operating_round
              end
            when Engine::Round::Operating
              or_round_finished
              if @round.round_num < @operating_rounds
                new_operating_round(@round.round_num + 1)
              else
                or_set_finished
                new_bank_round
              end
            end
        end

        def new_operating_round(round_num = 1)
          round = super
          log_skipped_operating_round(round_num) if round.entities.empty?
          round
        end

        def log_skipped_operating_round(round_num)
          @log << "No public corporations => #{round_description(self.class::OPERATING_ROUND_NAME, round_num)} is skipped"
        end

        def operating_round(round_num)
          G1892CT::Round::Operating.new(self, [
            G1892CT::Step::Bankrupt,
            Engine::Step::BuyCompany,
            Engine::Step::DiscardTrain,
            G1892CT::Step::Track,
            Engine::Step::Token,
            G1892CT::Step::Route,
            G1892CT::Step::Dividend,
            G1892CT::Step::BuyTrain,
            G1892CT::Step::RedeemShares,
            [Engine::Step::BuyCompany, { blocks: true }],
          ], round_num: round_num)
        end
      end
    end
  end
end
