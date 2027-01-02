# frozen_string_literal: true

require 'spec_helper'
require 'engine/auto_router'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:optional_rules) { [] }
  let(:game) { described_class.new(%w[a b c], seed: 1, optional_rules: optional_rules) }

  describe 'alternative destination setup' do
    it 'keeps the full token roster with the option off by default' do
      rule = described_class.meta::OPTIONAL_RULES.find { |option| option[:sym] == :alternative_destination_bonus }

      expect(rule).to include(short_name: 'Alternative Destination Bonus', default: false)
      expect(game.corporation_by_id('ENR').tokens.map(&:price)).to eq([0, 40, 60, 100])
    end

    context 'with Alternative Destination Bonus' do
      let(:optional_rules) { [:alternative_destination_bonus] }
      let(:corporation) { game.corporation_by_id('ENR') }

      it 'sets aside the last printed token of each railway and leaves BIO without tokens' do
        rosters = game.corporations.to_h { |corp| [corp.id, corp.tokens.map(&:price)] }

        expect(rosters.delete('ENR')).to eq([0, 40, 60])
        expect(rosters.delete('BIO')).to be_empty
        expect(rosters.size).to eq(7)
        expect(rosters.values).to all(eq([0, 40]))
      end

      it 'keeps all remaining Treasury shares available after par and the Investor allocation' do
        pass_all
        start_in_stock_round(corporation, investor_shares: 2)

        expect(corporation.reserved_shares).to be_empty
        expect(game.investor_shares(corporation)).to eq(2)
        expect(game.available_treasury_shares(corporation).size).to eq(6)

        buyer = game.current_entity
        share = game.available_treasury_shares(corporation).first
        process!(Engine::Action::BuyShares.new(buyer, shares: share, share_price: share.price))

        expect(share.owner).to eq(buyer)
      end
    end
  end

  shared_context 'ENR track from Abu Rudeis to Cairo' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:trains) { game.depot.upcoming.select { |train| train.name == '3T' }.take(2) }

    def lay(hex_id, name, rotation)
      hex = game.hex_by_id(hex_id)
      tile = game.tiles.find { |t| t.name == name }
      tile.rotate!(rotation)
      game.update_tile_lists(tile, hex.tile)
      hex.lay(tile)
    end

    def real_route(train, routes, *hex_ids)
      Engine::Route.new(game, game.phase, train, routes: routes).tap do |route|
        hex_ids.each { |hex_id| route.touch_node(stop(hex_id)) }
      end
    end

    def linked_routes
      routes = []
      routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
      routes << real_route(trains[1], routes, 'F23', 'E24', 'D25')
    end

    before do
      lay('H25', '57', 2)
      lay('G24', '4', 2)
      lay('F23', '6', 5)
      lay('E24', '4', 1)
      lay('D25', '57', 1)
      game.graph.clear
      stop('F23').place_token(corporation, corporation.tokens.first, free: true, check_tokenable: false)
      trains.each { |train| game.buy_train(corporation, train, :free) }
    end
  end

  describe 'destination markers' do
    def marker_names(hex_id)
      game.hex_by_id(hex_id).tile.icons.map(&:name)
    end

    it 'marks each destination of each corporation on the map' do
      game.corporations.each do |corporation|
        game.destinations(corporation).each do |hex_id|
          expect(marker_names(hex_id)).to include("#{corporation.id}_destination")
        end
      end
    end

    it 'shows every destination of a shared hex' do
      expect(marker_names('M18')).to include('JJR_destination', 'JVR_destination')
    end

    it 'uses a destination icon that exists for every corporation with destinations' do
      game.corporations.reject { |corporation| game.destinations(corporation).empty? }.each do |corporation|
        expect(File).to exist("public/icons/#{game.destination_icon(corporation)}.svg")
      end
    end

    it 'moves the JJR marker on Jerusalem to the left corner, clear of the terrain cost' do
      locations = game.hex_by_id('M18').tile.icons.to_h { |icon| [icon.name, icon.loc] }

      expect(locations).to eq('JJR_destination' => '1.5', 'JVR_destination' => nil)
    end

    it 'keeps the markers when a tile is laid on the hex' do
      hex = game.hex_by_id('M18')
      hex.lay(game.tiles.find { |tile| tile.name == '57' })

      expect(marker_names('M18')).to include('JJR_destination', 'JVR_destination')
    end
  end

  describe 'destinations' do
    include_context 'ENR track from Abu Rudeis to Cairo'

    def card_rows
      game.status_array(corporation).map(&:first)
    end

    def reach_logs
      messages.grep(/reaches its destination/)
    end

    it 'lists both destinations on the card, unchecked before they are reached' do
      expect(card_rows).to eq(['Destinations:', 'Cairo (D25)', 'Suez (G24)'])
    end

    it 'reaches destinations on routes linked to the home station, checking them on the card' do
      game.reach_destinations!(linked_routes)

      expect(game.reached_destinations(corporation)).to contain_exactly('D25', 'G24')
      expect(card_rows).to eq(['Destinations:', '✓ Cairo (D25)', '✓ Suez (G24)'])
      expect(reach_logs).to eq([
        'ENR reaches its destination Cairo (D25)',
        'ENR reaches its destination Suez (G24)',
      ])
    end

    it 'keeps the map markers of reached destinations' do
      game.reach_destinations!(linked_routes)

      expect(game.hex_by_id('D25').tile.icons.map(&:name)).to include('ENR_destination')
      expect(game.hex_by_id('G24').tile.icons.map(&:name)).to include('ENR_destination')
    end

    it 'reaches only the destinations the routes stop at' do
      game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])

      expect(card_rows).to eq(['Destinations:', 'Cairo (D25)', '✓ Suez (G24)'])
    end

    it 'does not reach a destination on a route that is not linked to the home station' do
      stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
      routes = []
      routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
      routes << real_route(trains[1], routes, 'E24', 'D25')

      game.reach_destinations!(routes)

      expect(game.reached_destinations(corporation)).to eq(['G24'])
    end

    it 'does not reach a town destination that an express train runs through without stopping' do
      express = game.depot.upcoming.find { |train| train.name == '4E' }
      game.buy_train(corporation, express, :free)

      game.reach_destinations!([real_route(express, [], 'H25', 'G24', 'F23')])

      expect(game.reached_destinations(corporation)).to be_empty
    end

    it 'reaches each destination once' do
      game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])
      game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])

      expect(reach_logs.size).to eq(1)
    end

    context 'when the second destination is reached' do
      before { corporation.share_price = game.stock_market.par_prices.find { |price| price.price == 100 } }

      it 'places the reserved shares in the Bank Pool and pays their market value to the corporation' do
        game.reserve_shares!(corporation)
        reserved = corporation.reserved_shares

        game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])

        expect(game.share_pool.shares_of(corporation)).to be_empty
        expect(corporation.cash).to eq(0)

        game.reach_destinations!(linked_routes)

        expect(game.share_pool.shares_of(corporation)).to match_array(reserved)
        expect(reserved.map(&:buyable).uniq).to eq([true])
        expect(corporation.reserved_shares).to be_empty
        expect(corporation.cash).to eq(200)
        expect(messages.last).to eq(
          "ENR's 2 reserved shares are placed in the Bank Pool; ENR receives 200 L"
        )
      end

      it 'moves nothing while no shares are reserved' do
        game.reach_destinations!(linked_routes)

        expect(game.share_pool.shares_of(corporation)).to be_empty
        expect(corporation.cash).to eq(0)
      end
    end

    it 'is checked when routes are run' do
      routes = linked_routes
      round = double('round', 'routes=': nil, 'extra_revenue=': nil, routes: routes)
      step = Engine::Game::G1892CT::Step::Route.new(game, round)

      step.process_run_routes(Engine::Action::RunRoutes.new(corporation, routes: routes))

      expect(game.reached_destinations(corporation)).to contain_exactly('D25', 'G24')
    end
  end

  describe 'destination flow' do
    include_context 'ENR track from Abu Rudeis to Cairo'

    def process(action)
      game.process_action(action)
      raise game.exception if game.exception
    end

    def pass_turn_until
      pass_turn until yield
    end

    def at_route_step?
      game.round.active_step.is_a?(Engine::Game::G1892CT::Step::Route)
    end

    def run_routes(routes)
      process(Engine::Action::RunRoutes.new(corporation, routes: routes))
    end

    def withhold
      process(Engine::Action::Dividend.new(corporation, kind: 'withhold'))
    end

    def suez_route
      [real_route(trains[0], [], 'H25', 'G24', 'F23')]
    end

    def routes_meeting_at_blocked_city
      home_token = corporation.tokens.first
      home_token.remove!
      stop('H25').place_token(corporation, home_token, free: true, check_tokenable: false)
      stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
      opponent = game.corporation_by_id('DHR')
      stop('F23').place_token(opponent, opponent.next_token, free: true, check_tokenable: false)
      game.clear_graph
      linked_routes
    end

    def card_rows
      game.status_array(corporation).map(&:first)
    end

    before do
      pass_all
      game.players.each { |player| game.bank.spend(500, player) }
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      process(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 2)
      pass_turn_until { at_route_step? }
    end

    it 'reaches the destinations over two operating rounds and then releases the reserved shares' do
      reserved = corporation.reserved_shares
      expect(reserved.size).to eq(2)
      expect(game.round.round_num).to eq(1)

      run_routes(suez_route)

      expect(game.reached_destinations(corporation)).to eq(['G24'])
      expect(card_rows).to eq(['Investor holds 2 shares (20%)', 'Destinations:', 'Cairo (D25)', '✓ Suez (G24)'])
      expect(corporation.reserved_shares).to match_array(reserved)
      expect(game.share_pool.shares_of(corporation)).to be_empty

      withhold
      pass_turn_until { at_route_step? }
      expect(game.round.round_num).to eq(2)
      cash = corporation.cash

      run_routes(linked_routes)

      expect(game.reached_destinations(corporation)).to eq(%w[G24 D25])
      expect(card_rows).to eq(['Investor holds 2 shares (20%)', 'Destinations:', '✓ Cairo (D25)', '✓ Suez (G24)'])
      expect(corporation.reserved_shares).to be_empty
      expect(game.share_pool.shares_of(corporation)).to match_array(reserved)
      expect(corporation.cash - cash).to eq(2 * corporation.share_price.price)
      expect(messages.grep(/reaches its destination/).size).to eq(2)

      withhold
      pass_turn_until { game.round.is_a?(Engine::Game::G1892CT::Round::Stock) }
      buyer = game.current_entity
      share = game.share_pool.shares_of(corporation).first
      process(Engine::Action::BuyShares.new(buyer, shares: share, share_price: share.price))

      expect(share.owner).to eq(buyer)
    end

    it 'does not reach a destination when the routes are not linked to the home station' do
      stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
      routes = []
      routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
      routes << real_route(trains[1], routes, 'E24', 'D25')

      run_routes(routes)

      expect(game.reached_destinations(corporation)).to eq(['G24'])
      expect(corporation.reserved_shares.size).to eq(2)
    end

    it 'links two valid trains that terminate from opposite sides at the same blocking token' do
      routes = routes_meeting_at_blocked_city
      blocked_city = stop('F23')

      expect(blocked_city.blocks?(corporation)).to be(true)
      expect(routes.map { |route| route.visited_stops.values_at(0, -1) }).to all(include(blocked_city))
      expect(routes.last.visited_stops).not_to include(game.home_station(corporation))

      run_routes(routes)

      expect(game.reached_destinations(corporation)).to contain_exactly('G24', 'D25')
      expect(corporation.reserved_shares).to be_empty
    end

    context 'with Alternative Destination Bonus' do
      let(:optional_rules) { [:alternative_destination_bonus] }

      it 'unlocks the last token at its printed cost when Suez is reached before Cairo' do
        cash = corporation.cash

        expect(corporation.tokens.map(&:price)).to eq([0, 40, 60])
        expect(card_rows).to include('100 L station token reserved until the first destination')

        run_routes(suez_route)

        expect(game.reached_destinations(corporation)).to eq(['G24'])
        expect(corporation.tokens.map(&:price)).to eq([0, 40, 60, 100])
        expect(corporation.unplaced_tokens).to include(corporation.tokens.last)
        expect(corporation.cash).to eq(cash)
        expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::Dividend)
        expect(card_rows).not_to include('100 L station token reserved until the first destination')
      end

      { 67 => 200, 100 => 200, 151 => 302 }.each do |cmv, bonus|
        it "pays #{bonus} L into the Treasury at #{cmv} L CMV on reaching the second destination" do
          run_routes(suez_route)
          withhold
          pass_turn_until { at_route_step? }

          corporation.share_price = game.stock_market.market.flatten.compact.find { |price| price.price == cmv }
          treasury = corporation.cash
          routes = linked_routes
          route_revenue = game.routes_revenue(routes)
          run_routes(routes)

          expect(game.reached_destinations(corporation)).to eq(%w[G24 D25])
          expect(corporation.cash - treasury).to eq(bonus)
          expect(corporation.share_price.price).to eq(cmv)
          expect(game.share_pool.shares_of(corporation)).to be_empty
          expect(game.round.active_step.total_revenue).to eq(route_revenue)
        end
      end

      it 'unlocks the token and pays the Treasury once when both destinations are reached in one run' do
        treasury = corporation.cash
        routes = routes_meeting_at_blocked_city
        expect(stop('F23').blocks?(corporation)).to be(true)

        run_routes(routes)

        expect(game.reached_destinations(corporation)).to contain_exactly('G24', 'D25')
        expect(corporation.tokens.map(&:price)).to eq([0, 40, 60, 100])
        expect(corporation.cash - treasury).to eq(200)

        withhold
        pass_turn_until { at_route_step? }
        treasury = corporation.cash
        run_routes(linked_routes)

        expect(corporation.tokens.map(&:price)).to eq([0, 40, 60, 100])
        expect(corporation.cash).to eq(treasury)
      end
    end
  end

  describe 'reserved shares' do
    let(:corporation) { game.corporation_by_id('ENR') }

    before do
      pass_all
      game.players.each { |player| game.bank.spend(500, player) }
    end

    it 'reserves two treasury shares when a corporation starts' do
      start_in_stock_round(corporation)

      expect(corporation.reserved_shares.size).to eq(2)
      expect(corporation.reserved_shares.map(&:owner).uniq).to eq([corporation])
      expect(corporation.reserved_shares.map(&:president).uniq).to eq([false])
      expect(messages).to include('2 shares of ENR are reserved until both its destinations are reached')
    end

    it 'reserves no shares of corporations that have not started' do
      expect(game.corporations.flat_map(&:reserved_shares)).to be_empty
    end

    it 'keeps the reserved shares out of the Investor Private' do
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 3)

      expect(game.investor_company(corporation).shares.map(&:buyable).uniq).to eq([true])
      expect(corporation.reserved_shares.map(&:owner).uniq).to eq([corporation])
    end

    it 'cannot be bought' do
      start_in_stock_round(corporation)

      buyable = corporation.shares_of(corporation).select(&:buyable)
      expect(buyable.size).to eq(corporation.shares_of(corporation).size - 2)
      expect(corporation.reserved_shares.map { |share| share.to_bundle.buyable }.uniq).to eq([false])
    end

    {
      'is sold out with every unreserved share held by players' => [6, 0, true],
      'is not sold out while unreserved shares remain in the treasury' => [5, 0, false],
      'is not sold out while a share is in the Bank Pool' => [5, 1, false],
    }.each do |title, (to_players, to_pool, sold_out)|
      it title do
        start_in_stock_round(corporation)
        treasury = corporation.shares_of(corporation).select(&:buyable)
        game.share_pool.transfer_shares(Engine::ShareBundle.new(treasury.first(to_players)), corporation.owner)
        treasury.drop(to_players).first(to_pool).each do |share|
          game.share_pool.transfer_shares(share.to_bundle, game.share_pool)
        end

        expect(treasury.size).to eq(6)
        expect(game.sold_out?(corporation)).to be(sold_out)
      end
    end

    it 'counts shares held by a bank-owned Investor Private for the sold out check' do
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 2)
      buyer = corporation.owner
      game.share_pool.transfer_shares(Engine::ShareBundle.new(corporation.shares_of(corporation).select(&:buyable)), buyer)

      expect(game.investor_company(corporation).owner).to eq(game.bank)
      expect(game.investor_percent(corporation)).to eq(20)
      expect(game.sold_out?(corporation)).to be(true)
    end
  end

  describe 'Oil Bonus' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:abu_rudeis) { game.hex_by_id('H25') }

    def route(*hex_ids)
      double('route', corporation: corporation, stops: hex_ids.map { |hex_id| stop(hex_id) }, routes: [])
    end

    def run(*routes)
      routes.each { |r| allow(r).to receive(:routes).and_return(routes) }
      routes.map { |r| game.oil_bonus(r) }
    end

    def place_token(hex_id)
      stop(hex_id).place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
    end

    it 'pays nothing before the Oil Fields token is placed' do
      expect(run(route('H25', 'D25'))).to eq([0])
    end

    context 'with the Oil Fields token on Abu Rudeis' do
      before { game.place_oil_fields_token!(abu_rudeis) }

      it 'adds 10 each for a listed city and a token, on the same stop' do
        expect(run(route('H25', 'D25'))).to eq([10])

        place_token('D25')

        expect(run(route('H25', 'D25'))).to eq([20])
      end

      it 'lists the cities named in the SSSC description' do
        names = Engine::Game::G1892CT::Game::OIL_BONUS_HEXES.map { |id| game.hex_by_id(id).location_name }
        expect(game.company_by_id('SSSC').desc).to include("#{names[0..-2].join(', ')} and #{names.last}.")
      end

      {
        'pays for each listed city, including Amman' => [[%w[H25 N17]], [10]],
        'pays nothing for a destination that is not a listed city' => [[%w[H25 G24]], [0]],
        'pays nothing for routes that do not stop at Abu Rudeis' => [[%w[F23 D25]], [0]],
        'counts routes linked by a shared city, paying the set bonus on the first route' =>
          [[%w[H25 F23], %w[F23 B21]], [20, 0]],
        'does not link routes that share only an offboard' => [[%w[H25 D31], %w[D31 B21]], [0, 0]],
        'leaves the stops of a disconnected route out of the set' => [[%w[H25 F23], %w[L15 M18]], [10, 0]],
        'counts each hex once for the whole set' => [[%w[H25 F23 D25], %w[F23 D25]], [20, 0]],
      }.each do |title, (hex_lists, bonuses)|
        it title do
          expect(run(*hex_lists.map { |hex_ids| route(*hex_ids) })).to eq(bonuses)
        end
      end
    end

    context 'with trains running on laid track' do
      include_context 'ENR track from Abu Rudeis to Cairo'

      before { game.place_oil_fields_token!(abu_rudeis) }

      it 'adds the bonus of the whole set to the revenue of the route that stops at Abu Rudeis' do
        abu_route, linked_route = linked_routes

        expect(abu_route.revenue).to eq(50 + 30)
        expect(linked_route.revenue).to eq(50)
      end

      it 'shows the bonus in the revenue string of that route only' do
        abu_route, linked_route = linked_routes

        expect(abu_route.revenue_str).to end_with('+ Oil 30 L')
        expect(linked_route.revenue_str).not_to include('Oil')
      end

      it 'counts only its own stops for a route without linked routes' do
        abu_route = real_route(trains[0], [], 'H25', 'G24', 'F23')

        expect(abu_route.revenue).to eq(50 + 20)
      end

      it 'leaves the stops of a disconnected route out of the bonus' do
        stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
        routes = []
        routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
        routes << real_route(trains[1], routes, 'E24', 'D25')

        expect(routes.map(&:revenue)).to eq([50 + 20, 30])
      end

      def plus_train(name)
        game.depot.upcoming.find { |train| train.name == name }.tap { |train| game.buy_train(corporation, train, :free) }
      end

      it 'scores an n+m train route that stops at Abu Rudeis' do
        abu_route = real_route(plus_train('2+2'), [], 'H25', 'G24', 'F23')

        expect(abu_route.revenue).to eq(50 + 20)
        expect(abu_route.revenue_str).to end_with('+ Oil 20 L')
      end

      it 'pays the set bonus when n+m trains run linked routes' do
        routes = []
        routes << real_route(plus_train('2+2'), routes, 'H25', 'G24', 'F23')
        routes << real_route(plus_train('3+1'), routes, 'F23', 'E24', 'D25')

        expect(routes.map(&:revenue)).to eq([50 + 30, 50])
      end

      it 'pays the set bonus when the n+m train runs the linked route' do
        routes = []
        routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
        routes << real_route(plus_train('2D+2'), routes, 'F23', 'E24', 'D25')

        expect(routes.map(&:revenue)).to eq([50 + 30, (2 * 20) + 10 + (2 * 20)])
      end

      it 'includes the bonus when the auto-router scores route combinations' do
        router = Engine::AutoRouter.new(game)
        abu_route, linked_route = linked_routes

        expect(router.real_revenue([abu_route, linked_route])).to eq(130)
        expect(router.real_revenue([linked_route])).to eq(50)
      end
    end
  end
end
