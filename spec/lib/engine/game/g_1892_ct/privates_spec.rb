# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  describe 'investor privates' do
    it 'creates one investor private per railway corporation' do
      investors = game.companies.select { |company| game.investor?(company) }
      railways = game.corporations.reject { |corporation| corporation == game.bio }

      expect(investors.size).to eq(railways.size)
      expect(investors.map { |company| game.investor_corporation(company) }).to match_array(railways)
      expect(game.company_by_id('INV-ENR').name).to eq('Investor: Egyptian National Railways')
    end

    it 'starts without an owner and is not available' do
      investors = game.companies.select { |company| game.investor?(company) }

      expect(investors.map(&:owner).uniq).to eq([nil])
      expect(available_syms).not_to include(*investors.map(&:sym))
    end

    it 'shows the shares an investor holds on its card and on its corporation' do
      enr = game.corporation_by_id('ENR')
      investor = game.investor_company(enr)
      expect(game.company_status_str(investor)).to be_nil
      expect(game.status_array(enr).map(&:first)).not_to include(a_string_starting_with('Investor'))

      pass_all
      start_in_stock_round(enr, investor_shares: 2)

      expect(game.company_status_str(investor)).to eq('Holds 2 shares (20%) of ENR')
      expect(game.status_array(enr).first).to eq(['Investor holds 2 shares (20%)'])
    end

    it 'shows nothing for a corporation started without investor shares' do
      enr = game.corporation_by_id('ENR')
      pass_all
      start_in_stock_round(enr, investor_shares: 0)

      expect(game.company_status_str(game.investor_company(enr))).to be_nil
      expect(game.status_array(enr).map(&:first)).not_to include(a_string_starting_with('Investor'))
    end
  end

  describe 'regular privates' do
    it 'start in the bank pool' do
      regular = game.companies.reject { |company| game.investor?(company) }

      expect(regular.map(&:owner).uniq).to eq([game.bank])
    end

    it 'offers only yellow privates in the first stock round' do
      pass_all

      expect(game.round).to be_a(Engine::Round::Stock)
      step = game.round.active_step
      placeable = game.companies.select { |company| step.can_bid_company?(game.current_entity, company) }
      expect(placeable.map(&:sym)).to match_array(%w[ATCo CTCo PhSN 2PT])
    end

    it 'makes privates available by phase colour' do
      expect(available_syms).to match_array(%w[ATCo CTCo PhSN 2PT])

      advance_to_phase('B')
      expect(available_syms).to match_array(%w[ATCo CTCo PhSN 2PT BTLC SCMC DT&E CdCS SD&O Mt&B DALi 3TR])

      advance_to_phase('D')
      expect(available_syms).to include('DLEg', 'SSSC')
      expect(available_syms).not_to include('ANCo')

      advance_to_phase('G')
      expect(available_syms).to include('ANCo')
    end
  end

  describe 'private sets' do
    let(:core) { %w[CTCo BTLC SCMC DT&E CdCS DLEg SSSC] }
    let(:optional_1) { %w[ATCo 2PT SD&O Mt&B 3TR] }
    let(:optional_2) { %w[PhSN DALi ANCo] }

    def regular_syms(game)
      game.companies.reject { |company| game.investor?(company) }.map(&:sym)
    end

    def game_with(rule, seed: 1)
      described_class.new(%w[a b c], seed: seed, optional_rules: [rule].compact)
    end

    it 'plays with all privates by default' do
      expect(regular_syms(game)).to match_array(core + optional_1 + optional_2)
    end

    it 'plays with only the Core privates' do
      expect(regular_syms(game_with(:core_only))).to match_array(core)
    end

    it 'adds Optional 1 to the Core' do
      expect(regular_syms(game_with(:core_optional_1))).to match_array(core + optional_1)
    end

    it 'adds Optional 2 to the Core' do
      expect(regular_syms(game_with(:core_optional_2))).to match_array(core + optional_2)
    end

    it 'draws 3 Optional 1 and 2 Optional 2 privates at random' do
      [1, 2, 3, 4].each do |seed|
        syms = regular_syms(game_with(:core_random, seed: seed))

        expect(syms & core).to match_array(core)
        expect((syms & optional_1).size).to eq(3)
        expect((syms & optional_2).size).to eq(2)
      end
    end

    it 'draws the same privates for the same seed' do
      expect(regular_syms(game_with(:core_random, seed: 7))).to eq(regular_syms(game_with(:core_random, seed: 7)))
    end

    it 'closes and logs the privates not in play' do
      g = game_with(:core_optional_2)

      expect(optional_1.map { |sym| g.company_by_id(sym) }).to all(be_closed)
      expect(g.log.map(&:message)).to include("Privates not in play: #{optional_1.join(', ')}")
    end

    it 'keeps the 3T in the depot and gives no 2P train without 3TR and 2PT' do
      g = game_with(:core_only)
      g.phase.next! until g.phase.name == 'D'

      expect(g.depot.upcoming.map(&:name)).to include('3T')
      expect(g.depot.upcoming.map(&:name)).not_to include('2P')
    end
  end

  describe 'train and port privates' do
    let(:player) { game.players.first }
    let(:corporation) { game.corporation_by_id('ENR') }

    def buy_in_stock_round(sym)
      company = place_company(sym)
      game.close_auctions!
      company
    end

    def sell_to_corporation(company)
      seller = company.owner
      give_company(company, corporation)
      game.after_sell_company(corporation, company, company.value, seller)
    end

    def upcoming_count(name)
      game.depot.upcoming.count { |train| train.name == name }
    end

    it 'raises ATCo revenue to 30 in Brown phase' do
      company = game.company_by_id('ATCo')
      expect(company.revenue).to eq(10)

      advance_to_phase('D')
      expect(company.revenue).to eq(30)
    end

    it 'closes DALi in Brown phase' do
      advance_to_phase('C')
      expect(game.company_by_id('DALi')).not_to be_closed

      advance_to_phase('D')
      expect(game.company_by_id('DALi')).to be_closed
    end

    it 'adds 10 per port visited to routes of the corporation owning DALi' do
      route = double(corporation: corporation)
      stops = %w[B21 D25 L15 L15 M12].map { |id| double(hex: game.hex_by_id(id)) }
      expect(game.hex_bonus_revenue(route, stops)).to eq(0)

      give_company(game.company_by_id('DALi'), corporation)
      expect(game.hex_bonus_revenue(route, stops)).to eq(30)
    end

    describe 'city privates' do
      def route_to(*hex_ids)
        stops = hex_ids.map { |id| double(hex: game.hex_by_id(id)) }
        double(train: double, connection_hexes: [], halts: nil, node_signatures: [], stops: stops)
      end

      it 'pays the player owner 10 per train with revenue from the city' do
        give_company(game.company_by_id('CTCo'), player)
        cash = player.cash
        game.pay_city_privates!([route_to('D25', 'B21'), route_to('B21'), route_to('D25')])

        expect(player.cash).to eq(cash + 20)
      end

      it 'pays a corporation owner into its treasury' do
        give_company(game.company_by_id('BTLC'), corporation)
        cash = corporation.cash
        game.pay_city_privates!([route_to('M12')])

        expect(corporation.cash).to eq(cash + 10)
      end

      it 'pays each city private for its own city only' do
        give_company(game.company_by_id('CTCo'), player)
        give_company(game.company_by_id('DT&E'), corporation)
        player_cash = player.cash
        corporation_cash = corporation.cash
        game.pay_city_privates!([route_to('P13', 'M12'), route_to('P13')])

        expect(player.cash).to eq(player_cash)
        expect(corporation.cash).to eq(corporation_cash + 20)
      end

      it 'pays nothing for a train that visits the city without taking revenue from it' do
        give_company(game.company_by_id('CTCo'), player)
        cash = player.cash
        cairo = game.hex_by_id('D25').tile.cities.first
        alexandria = game.hex_by_id('B21').tile.cities.first
        route = double(visited_stops: [alexandria, cairo], stops: [alexandria])
        game.pay_city_privates!([route])

        expect(player.cash).to eq(cash)
      end

      it 'pays nothing while the bank owns the private' do
        bank_cash = game.bank.cash
        game.pay_city_privates!([route_to('D25', 'M12', 'P13')])

        expect(game.bank.cash).to eq(bank_cash)
      end

      it 'pays when the operating corporation runs' do
        give_company(game.company_by_id('CTCo'), player)
        cash = player.cash
        round = game.operating_round(1)
        round.routes = [route_to('D25')]
        step = Engine::Game::G1892CT::Step::Dividend.new(game, round)
        allow(game).to receive(:routes_revenue).and_return(30)
        allow(game).to receive(:routes_subsidy).and_return(0)
        corporation.share_price = game.stock_market.par_prices.first
        step.process_dividend(Engine::Action::Dividend.new(corporation, kind: 'withhold'))

        expect(round.routes).to be_empty
        expect(player.cash).to eq(cash + 10)
      end
    end

    it 'closes PhSN in Black phase' do
      advance_to_phase('E')
      expect(game.company_by_id('PhSN')).not_to be_closed

      advance_to_phase('F')
      expect(game.company_by_id('PhSN')).to be_closed
    end

    it 'adds 10 per port visited, including Port Sayid, to routes of the corporation owning PhSN' do
      route = double(corporation: corporation)
      stops = %w[B21 D25 G22 L15 L15 L17 M12].map { |id| double(hex: game.hex_by_id(id)) }
      expect(game.hex_bonus_revenue(route, stops)).to eq(0)

      give_company(game.company_by_id('PhSN'), corporation)
      expect(game.hex_bonus_revenue(route, stops)).to eq(50)
    end

    it 'offers ANCo from Grey phase and never closes it' do
      advance_to_phase('F')
      expect(available_syms).not_to include('ANCo')

      advance_to_phase('G')
      expect(available_syms).to include('ANCo')

      advance_to_phase('I')
      expect(game.company_by_id('ANCo')).not_to be_closed
    end

    it 'adds 10 per port visited, excluding Beirut, to routes of the corporation owning ANCo' do
      route = double(corporation: corporation)
      stops = %w[B21 D25 G22 L15 L15 L17 M12].map { |id| double(hex: game.hex_by_id(id)) }
      expect(game.hex_bonus_revenue(route, stops)).to eq(0)

      give_company(game.company_by_id('ANCo'), corporation)
      expect(game.hex_bonus_revenue(route, stops)).to eq(40)
    end

    it 'pays port bonuses at the ports named in each description' do
      ports = {
        'PhSN' => ['Alexandria', 'Beirut', 'Jaffa', 'Haifa', 'Port Sayid'],
        'DALi' => %w[Alexandria Beirut Jaffa Haifa],
        'ANCo' => ['Alexandria', 'Jaffa', 'Haifa', 'Port Sayid'],
      }

      ports.each do |sym, names|
        company = game.company_by_id(sym)
        hex_names = company.abilities.find { |a| a.type == :hex_bonus }.hexes.map { |id| game.hex_by_id(id).location_name }
        expect(hex_names).to eq(names), sym
        expect(company.desc).to include(names.join(', ')), sym
      end
    end

    it 'keeps the 2P train out of the depot' do
      expect(game.depot.upcoming.map(&:name)).not_to include('2P')
      expect(game.depot.depot_trains.map(&:name)).not_to include('2P')
    end

    it 'turns 2PT held by a corporation into a permanent extra 2P train in Brown phase' do
      company = game.company_by_id('2PT')
      give_company(company, corporation)
      advance_to_phase('C')
      expect(corporation.trains).to be_empty

      advance_to_phase('D')
      train = corporation.trains.first
      expect(company).to be_closed
      expect(train.name).to eq('2P')
      expect(train.rusts_on).to be_nil
      expect(train.extra).to be(true)
      expect(train.buyable).to be(false)
      expect(game.num_corp_trains(corporation)).to eq(0)
    end

    it 'closes 2PT bought by a corporation before Brown phase when Brown phase starts' do
      advance_to_phase('C')
      company = game.company_by_id('2PT')
      give_company(company, player)
      sell_to_corporation(company)
      expect(company).not_to be_closed
      expect(corporation.trains).to be_empty

      advance_to_phase('D')
      expect(company).to be_closed
      expect(corporation.trains.map(&:name)).to eq(['2P'])
    end

    %w[D E F G H I].each do |phase|
      it "closes 2PT bought by a corporation in phase #{phase} and turns it into the 2P train" do
        advance_to_phase(phase)
        company = game.company_by_id('2PT')
        give_company(company, player)
        sell_to_corporation(company)

        expect(company).to be_closed
        expect(corporation.trains.map(&:name)).to eq(['2P'])
      end
    end

    it 'does not let the 2P train satisfy the minimum train requirement' do
      give_company(game.company_by_id('2PT'), corporation)
      advance_to_phase('D')
      allow(game.graph).to receive(:route_info).with(corporation).and_return(route_train_purchase: true)
      expect(corporation.trains.map(&:name)).to eq(['2P'])
      expect(game.must_buy_train?(corporation)).to be(true)

      game.buy_train(corporation, game.depot.depot_trains.first, :free)
      expect(game.must_buy_train?(corporation)).to be(false)
    end

    it 'leaves 2PT held by a player unchanged in Brown phase' do
      give_company(game.company_by_id('2PT'), player)
      advance_to_phase('D')

      expect(game.company_by_id('2PT')).not_to be_closed
    end

    it 'reserves a 3T when a player buys 3TR and delivers it when sold to a corporation' do
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')

      expect(game.reserved_train.name).to eq('3T')
      expect(upcoming_count('3T')).to eq(3)

      sell_to_corporation(company)
      expect(company).to be_closed
      expect(game.reserved_train).to be_nil
      expect(corporation.trains.map(&:name)).to eq(['3T'])
      expect(corporation.cash).to eq(0)
      expect(game.phase.name).to eq('B')
    end

    it 'holds a reserved 3+1 for the corporation until its phase arrives, without changing phase' do
      pass_all
      advance_to_phase('B')
      game.depot.upcoming.select { |train| train.name == '3T' }.each { |train| game.depot.remove_train(train) }
      company = buy_in_stock_round('3TR')
      reserved = game.reserved_train
      expect(reserved.name).to eq('3+1')
      expect(upcoming_count('3+1')).to eq(2)
      sell_to_corporation(company)

      expect(game.phase.name).to eq('B')
      expect(company).not_to be_closed
      expect(company.owner).to eq(corporation)
      expect(corporation.trains).to be_empty

      advance_to_phase('C')
      expect(corporation.trains).to be_empty

      advance_to_phase('D')
      expect(company).to be_closed
      expect(corporation.trains).to eq([reserved])
    end

    def operate_with_full_train_limit
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')
      game.players.each { |p| game.bank.spend(500, p) }
      start_in_stock_round(corporation)
      game.process_action(Engine::Action::Pass.new(game.current_entity)) until game.round.is_a?(Engine::Round::Operating)
      4.times { game.buy_train(corporation, game.depot.upcoming.first, :free) }
      company
    end

    def expect_immediate_discard(company)
      game.process_action(Engine::Action::BuyCompany.new(corporation, company: company, price: company.value))

      expect(corporation.trains.size).to eq(5)
      expect(game.round.active_step).to be_a(Engine::Step::DiscardTrain)
      expect(game.round.active_step.actions(corporation)).to eq(%w[discard_train])
    end

    it 'makes a corporation pushed over its train limit by 3TR at the start of its turn discard immediately' do
      company = operate_with_full_train_limit
      expect(game.round.active_step).to be_a(Engine::Step::Track)

      expect_immediate_discard(company)
    end

    it 'makes a corporation pushed over its train limit by 3TR at the end of its turn discard immediately' do
      company = operate_with_full_train_limit
      game.process_action(Engine::Action::Pass.new(corporation))
      expect(game.round.active_step).to be_a(Engine::Step::BuyCompany)
      expect(game.round.active_step).to eq(game.round.steps.last)

      expect_immediate_discard(company)
    end

    it 'closes 3TR in Brown phase if no player bought it' do
      advance_to_phase('D')

      expect(game.company_by_id('3TR')).to be_closed
    end

    it 'keeps 3TR held by a player open in Brown phase' do
      pass_all
      advance_to_phase('B')
      buy_in_stock_round('3TR')
      advance_to_phase('D')

      expect(game.company_by_id('3TR')).not_to be_closed
    end

    it 'closes 3TR when its reserved train rusts' do
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')
      reserved = game.reserved_train
      rusting = game.depot.trains.find { |train| train.name == '2D+2' }
      game.rust_trains!(rusting, corporation)

      expect(reserved.rusted).to be(true)
      expect(company).to be_closed
      expect(game.reserved_train).to be_nil
    end
  end

  [
    { sym: 'SD&O', terrain: 'swamp', hex: 'D19', cost: 50, other_hex: 'K22' },
    { sym: 'Mt&B', terrain: 'mountain', hex: 'J27', cost: 40, other_hex: 'D19' },
  ].each do |terrain_private|
    sym, terrain, hex, cost, other_hex = terrain_private.values_at(:sym, :terrain, :hex, :cost, :other_hex)

    describe sym do
      let(:company) { game.company_by_id(sym) }
      let(:builder) { game.corporation_by_id('ENR') }
      let(:other_corporation) { game.corporation_by_id('DHR') }
      let(:player) { game.players.first }

      before { game.bank.spend(500, builder) }

      it "pays its player owner 10 for a yellow tile built on a #{terrain}, while the builder pays the full cost" do
        give_company(company, player)
        cash = [player.cash, builder.cash]
        build('9', hex)

        expect([player.cash, builder.cash]).to eq([cash[0] + 10, cash[1] - cost])
      end

      it "pays its corporation owner 10 when another corporation builds on a #{terrain}" do
        give_company(company, other_corporation)
        cash = other_corporation.cash
        build('9', hex)

        expect(other_corporation.cash).to eq(cash + 10)
      end

      it "pays its corporation owner 10 when it builds on a #{terrain} itself" do
        give_company(company, builder)
        cash = builder.cash
        build('9', hex)

        expect(builder.cash).to eq(cash - cost + 10)
      end

      it 'pays nobody while the bank holds it' do
        cash = (game.players + [other_corporation]).map(&:cash)
        build('9', hex)

        expect((game.players + [other_corporation]).map(&:cash)).to eq(cash)
        expect(messages.grep(/earns/)).to be_empty
      end

      it "pays nothing for a build on a hex without #{terrain}" do
        give_company(company, player)
        cash = player.cash
        build('9', other_hex)

        expect(player.cash).to eq(cash)
      end

      it "pays nothing for an upgrade on a #{terrain} hex" do
        give_company(company, player)
        build('9', hex)
        advance_to_phase('B')
        cash = player.cash
        build('18', hex)

        expect(player.cash).to eq(cash)
      end
    end
  end

  [
    {
      sym: 'CdCS',
      hex: 'G22',
      phase: 'B',
      crossings: { 'CTS1' => [[1, 4]], 'CTS2' => [[2, 4]] },
      uncrossings: { 'CTS1' => [[0, 3], [2, 5]], 'CTS2' => [[1, 5]] },
    },
  ].each do |bridge|
    sym, bridge_hex, phase, crossings, uncrossings = bridge.values_at(:sym, :hex, :phase, :crossings, :uncrossings)

    describe sym do
      let(:company) { game.company_by_id(sym) }
      let(:hex) { game.hex_by_id(bridge_hex) }
      let(:purchase_build_step_class) { Engine::Game::G1892CT::Step::PurchaseBuild }

      def track_step
        Engine::Step::Track.new(game, game.round)
      end

      def blocker
        track_step.ability_blocking_hex(game.corporation_by_id('ENR'), hex)&.owner
      end

      def win_company(phase)
        pass_all
        advance_to_phase(phase)
        place_company(company.sym)
        pass_turn until game.round.active_step.is_a?(purchase_build_step_class)
        company.owner
      end

      def bridge_tile(name)
        game.tiles.find { |tile| tile.name == name }
      end

      def legal_exits(tile_name)
        tile = bridge_tile(tile_name)
        step = game.round.active_step
        (0..5).select { |rotation| tile.rotate!(rotation) && step.legal_tile_rotation?(company, hex, tile) }
          .map { |rotation| tile.rotate!(rotation).exits.sort }.uniq.sort
      end

      def rotation_for(tile_name, exits)
        (0..5).find { |rotation| bridge_tile(tile_name).rotate!(rotation).exits.sort == exits }
      end

      def lay_bridge(tile_name, rotation)
        action = Engine::Action::LayTile.new(company, tile: bridge_tile(tile_name), hex: hex, rotation: rotation)
        game.process_action(action)
        raise game.exception if game.exception
      end

      it 'blocks its hex while the bank owns it' do
        expect(company.owner).to eq(game.bank)
        expect(blocker).to eq(company)
      end

      it 'makes the auction winner build the bridge before the round goes on, with no pass' do
        winner = win_company(phase)
        step = game.round.active_step

        expect(winner).to be_a(Engine::Player)
        expect(step.active_entities).to eq([company])
        expect(step.actions(company)).to eq(%w[lay_tile])
        expect(step.potential_tiles(company, hex).map(&:name)).to match_array(crossings.keys)
      end

      it 'keeps its hex blocked for corporations until the bridge is built' do
        win_company(phase)

        expect(blocker).to eq(company)
      end

      it 'allows only rotations that cross the canal' do
        win_company(phase)

        expect(crossings.keys.to_h { |tile_name| [tile_name, legal_exits(tile_name)] }).to eq(crossings)
      end

      uncrossings.each do |tile_name, tile_uncrossings|
        tile_uncrossings.each do |exits|
          it "rejects tile ##{tile_name} with exits #{exits}, which does not cross the canal" do
            win_company(phase)

            expect { lay_bridge(tile_name, rotation_for(tile_name, exits)) }
              .to raise_error(Engine::GameError, /not legally rotated/)
          end
        end
      end

      crossings.each do |tile_name, tile_crossings|
        it "builds tile ##{tile_name} for free, pays 50 to the winner and closes" do
          winner = win_company(phase)
          cash = winner.cash
          lay_bridge(tile_name, rotation_for(tile_name, tile_crossings.first))

          expect(hex.tile.name).to eq(tile_name)
          expect(winner.cash).to eq(cash + 50)
          expect(company).to be_closed
          expect(blocker).to be_nil
          expect(game.round.active_step).not_to be_a(purchase_build_step_class)
        end
      end
    end
  end

  describe 'DLEg' do
    let(:company) { game.company_by_id('DLEg') }
    let(:suez) { game.hex_by_id('G24') }

    def blocker
      Engine::Step::Track.new(game, game.round).ability_blocking_hex(game.corporation_by_id('ENR'), suez)&.owner
    end

    def win_dleg
      pass_all
      advance_to_phase('D')
      winner = game.current_entity
      cash = winner.cash
      place_company('DLEg')
      pass_turn until company.closed?
      [winner, cash]
    end

    it 'blocks Suez while the bank owns it' do
      expect(company.owner).to eq(game.bank)
      expect(blocker).to eq(company)
    end

    it 'has the town of Suez until the bridge is built' do
      expect(suez.tile.towns.size).to eq(1)
      expect(suez.location_name).to eq('Suez')
    end

    it 'builds tile CTS2 from F25 to H25 on Suez when a player wins it, refunds 50 and closes' do
      winner, cash = win_dleg

      expect(suez.tile.name).to eq('CTS2')
      expect(suez.tile.exits.sort).to eq([1, 5])
      expect(suez.neighbors.values_at(1, 5).map(&:id)).to eq(%w[F25 H25])
      expect(winner.cash).to eq(cash - 100 + 50)
      expect(company).to be_closed
      expect(blocker).to be_nil
      expect(game.round.active_step).not_to be_a(Engine::Game::G1892CT::Step::PurchaseBuild)
    end
  end

  describe 'SSSC' do
    let(:company) { game.company_by_id('SSSC') }
    let(:abu_rudeis) { game.hex_by_id('H25') }
    let(:corporation) { game.corporation_by_id('ENR') }

    def blocker
      Engine::Step::Track.new(game, game.round).ability_blocking_hex(corporation, abu_rudeis)&.owner
    end

    def win_sssc
      pass_all
      advance_to_phase('D')
      winner = game.current_entity
      place_company('SSSC')
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::PurchaseBuild)
      winner
    end

    def lay_city(tile_name)
      step = game.round.active_step
      tile = game.tiles.find { |t| t.name == tile_name }
      rotation = (0..5).find { |r| tile.rotate!(r) && step.legal_tile_rotation?(company, abu_rudeis, tile) }
      game.process_action(Engine::Action::LayTile.new(company, tile: tile, hex: abu_rudeis, rotation: rotation))
      raise game.exception if game.exception
    end

    it 'blocks Abu Rudeis while the bank owns it' do
      expect(company.owner).to eq(game.bank)
      expect(blocker).to eq(company)
    end

    it 'makes the auction winner lay a yellow city tile, with no pass' do
      winner = win_sssc
      step = game.round.active_step

      expect(company.owner).to eq(winner)
      expect(step.actions(company)).to eq(%w[lay_tile])
      expect(step.potential_tiles(company, abu_rudeis).map(&:name)).to match_array(%w[6 57 115])
      expect(blocker).to eq(company)
    end

    %w[6 57 115].each do |tile_name|
      it "lays tile ##{tile_name} for free with the Oil Fields token in its slot, then closes" do
        winner = win_sssc
        cash = winner.cash
        lay_city(tile_name)
        city = abu_rudeis.tile.cities.first

        expect(abu_rudeis.tile.name).to eq(tile_name)
        expect(city.tokens.map { |token| token&.type }).to eq([:neutral])
        expect(winner.cash).to eq(cash)
        expect(company).to be_closed
        expect(blocker).to be_nil
      end
    end

    it 'lets routes run through the Oil Fields city but leaves no slot for a station token' do
      win_sssc
      lay_city('57')
      city = abu_rudeis.tile.cities.first

      expect(city.blocks?(corporation)).to be(false)
      expect(city.tokenable?(corporation)).to be(false)
    end

    describe 'upgrading the Oil Fields city' do
      let(:green) { game.tiles.find { |t| t.name == '15' } }
      let(:track) { Engine::Game::G1892CT::Step::Track.new(game, game.round) }

      before do
        win_sssc
        lay_city('57')
        game.bank.spend(100, corporation)
        allow(track).to receive(:hex_neighbors).and_return((0..5).to_a)
        allow(track).to receive(:check_track_restrictions!)
      end

      def upgrade(rotation)
        green.rotate!(rotation)
        track.lay_tile(Engine::Action::LayTile.new(corporation, tile: green, hex: abu_rudeis, rotation: rotation))
      end

      def rotations(keeping_exits:)
        (0..5).select do |r|
          green.rotate!(r)
          next false unless green.exits.all? { |edge| abu_rudeis.neighbors[edge] }

          (abu_rudeis.tile.exits - green.exits).empty? == keeping_exits
        end
      end

      it 'keeps the Oil Fields token and the Oil Bonus' do
        upgrade(rotations(keeping_exits: true).first)
        city = abu_rudeis.tile.cities.first
        route = double('route', stops: [city])

        expect(abu_rudeis.tile.name).to eq('15')
        expect(city.tokens.compact.map(&:type)).to eq([:neutral])
        expect(game.oil_route_set([route])).to eq([route])
      end

      it 'rejects a rotation that drops the existing track, even with every exit facing land' do
        rotation = rotations(keeping_exits: false).first

        expect { upgrade(rotation) }.to raise_error(Engine::GameError, /not legally rotated/)
        expect(abu_rudeis.tile.name).to eq('57')
      end
    end
  end

  describe 'city privates' do
    def routes_through(*hex_lists)
      hex_lists.map { |hex_ids| double(stops: hex_ids.map { |hex_id| double(hex: game.hex_by_id(hex_id)) }) }
    end

    { 'CTCo' => 'D25', 'BTLC' => 'M12', 'DT&E' => 'P13' }.each do |sym, hex_id|
      it "pays the owner of #{sym} 10 per train taking revenue from #{hex_id}" do
        company = give_company(game.company_by_id(sym), player('a'))
        routes = routes_through([hex_id], [hex_id, 'B21'], ['B21'])

        expect { game.pay_city_privates!(routes) }.to change(player('a'), :cash).by(20)
        expect(messages.last).to eq("a receives 20 L from #{company.name} " \
                                    "(2 trains from #{game.hex_by_id(hex_id).location_name})")
      end
    end

    it 'pays nothing while the bank holds the private' do
      expect { game.pay_city_privates!(routes_through(['D25'])) }.not_to change(game.bank, :cash)
    end
  end

  describe 'private sales' do
    let(:seller) { game.players.last }
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:other_corporation) { game.corporation_by_id('DHR') }

    def buy(buyer, company, price)
      game.process_action(Engine::Action::BuyCompany.new(buyer, company: company, price: price))
      raise game.exception if game.exception
    end

    it 'prices every private other than the Investors from 1 to 150% of its face value, rounded down' do
      privates = game.companies.reject { |company| game.investor?(company) }

      expect(privates.map(&:min_price).uniq).to eq([1])
      expect(privates.map { |company| [company.value, company.max_price] })
        .to eq(privates.map { |company| [company.value, (company.value * 1.5).floor] })
      expect(game.company_by_id('ATCo').max_price).to eq(75)
    end

    it 'values an Investor Private at the current market value of its shares' do
      pass_all
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 135))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 2)
      investor = game.investor_company(corporation)
      expect(investor.value).to eq(134)

      game.stock_market.move_right(corporation)
      expect(investor.value).to eq(corporation.share_price.price * 2)
      expect([investor.min_price, investor.max_price]).to eq([1, investor.value])
    end

    it 'never offers a private held by a corporation to another corporation' do
      give_company(game.company_by_id('ATCo'), corporation)
      give_company(game.company_by_id('CTCo'), seller)

      expect(game.purchasable_companies(other_corporation).map(&:sym)).to eq(['CTCo'])
    end

    it 'lets a corporation buy from any player for 1 up to 150% of face value' do
      company = give_company(game.company_by_id('ATCo'), seller)
      step = Engine::Step::BuyCompany.new(game, game.round)
      game.round.define_singleton_method(:just_sold_company=) { |_| nil }
      game.round.define_singleton_method(:company_sellers) { @company_sellers ||= {} }
      game.bank.spend(500, corporation)

      expect { step.buy_company(corporation, company, 0, seller) }.to raise_error(Engine::GameError, /between/)
      expect { step.buy_company(corporation, company, 76, seller) }.to raise_error(Engine::GameError, /between/)
      step.buy_company(corporation, company, 75, seller)
      expect(company.owner).to eq(corporation)
    end

    it 'ends the operating round after a corporation buys a private while others are still bank-owned' do
      pass_all
      company = place_company('PhSN')
      game.close_auctions!
      start_in_stock_round(corporation)
      pass_until_round(Engine::Round::Operating)
      owner = company.owner
      game.process_action(Engine::Action::BuyCompany.new(corporation, company: company, price: company.value))
      expect(game.companies.select { |c| c.owner == game.bank && c.revenue.positive? }).not_to be_empty

      cash = corporation.cash
      pass_turn while game.round.round_num == 1 && !game.exception
      raise game.exception if game.exception

      expect(game.round).to be_a(Engine::Round::Operating)
      expect(game.round.round_num).to eq(2)
      expect(company.owner).to eq(corporation)
      expect(owner.companies).not_to include(company)
      expect(corporation.cash).to eq(cash + company.revenue)
    end

    describe 'corporation purchases at 0, 1, 2, 100% and 150% of face value' do
      price_point_names = ['0', '1', '2', '100% of face value', '150% of face value']

      let(:investor) { game.investor_company(corporation) }

      before do
        pass_all
        start_in_stock_round(corporation, investor_shares: 2)
        pass_until_round(Engine::Round::Operating)
        game.bank.spend(1000, corporation)
      end

      def price_points(company)
        [0, 1, 2, company.value, (company.value * 1.5).floor]
      end

      def attempt(company, price)
        game.process_action(Engine::Action::BuyCompany.new(corporation, company: company, price: price))
      end

      def expect_rejected(company, price)
        owner = company.owner
        cash = corporation.cash
        attempt(company, price)

        expect(game.exception).to be_a(Engine::GameError)
        expect(company.owner).to eq(owner)
        expect(corporation.cash).to eq(cash)
      end

      def expect_bought(company, price)
        cash = corporation.cash
        attempt(company, price)

        expect(game.exception).to be_nil
        expect(company.owner).to eq(corporation)
        expect(corporation.cash).to eq(cash - price)
      end

      def unsellable(company_sym, holder)
        company = company_sym == :investor ? investor : game.company_by_id(company_sym)
        case holder
        when :corporation then give_company(company, other_corporation)
        when :closed then give_company(company, seller).close!
        end
        company
      end

      {
        'a private held by another corporation' => ['ATCo', :corporation],
        'a private held by the bank' => ['ATCo', :bank],
        'a closed private' => ['ATCo', :closed],
        'an Investor held by another corporation' => %i[investor corporation],
        'an Investor held by the bank' => %i[investor bank],
      }.each do |label, (company_sym, holder)|
        [0, 1, 2, 3, 4].each do |point|
          it "rejects #{label} at #{price_point_names[point]}" do
            company = unsellable(company_sym, holder)

            expect(game.purchasable_companies(corporation)).not_to include(company)
            expect(game.round.actions_for(corporation)).not_to include('buy_company')
            expect_rejected(company, price_points(company)[point])
          end
        end
      end

      it 'prices a player-held private at 0, 1, 2, 100% and 150% of face value as 0, 1, 2, 50 and 75' do
        expect(price_points(game.company_by_id('ATCo'))).to eq([0, 1, 2, 50, 75])
      end

      it 'rejects a player-held private at 0' do
        expect_rejected(give_company(game.company_by_id('ATCo'), seller), 0)
      end

      [1, 2, 3, 4].each do |point|
        it "buys a player-held private at #{price_point_names[point]}" do
          company = give_company(game.company_by_id('ATCo'), seller)

          expect(game.purchasable_companies(corporation)).to include(company)
          expect_bought(company, price_points(company)[point])
        end
      end

      it 'prices a player-held Investor at 0, 1, 2, 100% and 150% of its value as 0, 1, 2, 134 and 201' do
        expect(price_points(investor)).to eq([0, 1, 2, 134, 201])
      end

      [0, 4].each do |point|
        it "rejects a player-held Investor at #{price_point_names[point]}" do
          give_company(investor, seller)

          expect_rejected(investor, price_points(investor)[point])
        end
      end

      [1, 2, 3].each do |point|
        it "buys a player-held Investor at #{price_point_names[point]}" do
          give_company(investor, seller)

          expect(game.purchasable_companies(corporation)).to include(investor)
          expect_bought(investor, price_points(investor)[point])
        end
      end
    end

    describe 'between players in the stock round' do
      before { pass_all }

      let(:buyer) { game.current_entity }

      it 'offers no privates of other players' do
        give_company(game.company_by_id('ATCo'), seller)
        step = game.round.active_step

        expect(step.actions(buyer)).not_to include('buy_company')
        expect(step.purchasable_companies(buyer)).to be_empty
      end

      it 'rejects buying a private from another player' do
        company = give_company(game.company_by_id('ATCo'), seller)

        expect { buy(buyer, company, company.value) }.to raise_error(Engine::GameError)
        expect(company.owner).to eq(seller)
      end
    end
  end
end
