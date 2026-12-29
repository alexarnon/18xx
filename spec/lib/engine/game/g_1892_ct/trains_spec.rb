# frozen_string_literal: true

require 'spec_helper'
require 'engine/auto_router'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  describe 'upcoming display' do
    it 'lists upcoming corporations and privates by phase colour' do
      expect(game.timeline).to eq([
        'Green (phase B): Corporations: ER, TSL. Privates: BTLC, SCMC, DT&E, CdCS, SD&O, Mt&B, DALi, 3TR',
        'Brown (phase D): Corporations: HJZ, JVR. Privates: DLEg, SSSC',
        'Gray (phase G): Corporations: PR. Privates: ANCo',
      ])
    end

    it 'drops a colour from the timeline once it is available' do
      game.phase.next!
      expect(game.timeline.map { |line| line.split(':').first }).to eq(['Brown (phase D)', 'Gray (phase G)'])
    end

    it 'lists only the privates in play' do
      core_only = described_class.new(%w[a b c], seed: 1, optional_rules: [:core_only])
      expect(core_only.timeline.last).to eq('Gray (phase G): Corporations: PR')
    end

    it 'shows upcoming privates among the bank-held companies' do
      expect(game.unowned_purchasable_companies(nil).map(&:sym)).to include('BTLC', 'ANCo')
    end

    it 'labels privates not yet available with their colour' do
      expect(game.company_status_str(game.company_by_id('BTLC'))).to eq('Available in Green (phase B)')
      expect(game.company_status_str(game.company_by_id('ATCo'))).to be_nil
      game.phase.next!
      expect(game.company_status_str(game.company_by_id('BTLC'))).to be_nil
    end

    it 'labels corporations not yet available with their colour' do
      expect(game.status_str(game.corporation_by_id('ER'))).to eq('Available in Green (phase B)')
      expect(game.status_str(game.corporation_by_id('PR'))).to eq('Available in Gray (phase G)')
      expect(game.status_str(game.corporation_by_id('ENR'))).to be_nil
      expect(game.status_str(game.bio)).to be_nil
      game.phase.next!
      expect(game.status_str(game.corporation_by_id('ER'))).to be_nil
    end

    it 'lists only available corporations in the stock round' do
      game.players.size.times { game.process_action(Engine::Action::Pass.new(game.current_entity)) }
      step = game.round.active_step

      expect(step.visible_corporations.map(&:id)).to eq(%w[ENR DHR JJR])
      game.phase.next!
      expect(step.visible_corporations.map(&:id)).to eq(%w[ENR DHR JJR ER TSL])
    end
  end

  describe 'trains between corporations' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:seller) { game.corporation_by_id('DHR') }
    let(:seller_president) { (game.players - [corporation.owner]).first }

    def step
      game.round.active_step
    end

    def reach_buy_train
      pass_all
      advance_to_phase('B')
      game.players.each { |p| game.bank.spend(500, p) }
      start_in_stock_round(corporation)
      pass_turn until step.is_a?(Engine::Game::G1892CT::Step::BuyTrain)
    end

    def start_seller
      game.par_corporation(seller, game.stock_market.par_prices.find { |price| price.price == 67 })
      seller.ipoed = true
      game.share_pool.transfer_shares(seller.presidents_share.to_bundle, seller_president)
    end

    def seller_train
      start_seller
      train = game.depot.depot_trains.find { |t| t.name == '2T' }
      game.buy_train(seller, train, :free)
      train
    end

    def seller_permanent_train
      start_seller
      company = game.company_by_id('2PT')
      company.owner.companies.delete(company) if company.owner.respond_to?(:companies)
      company.owner = seller
      seller.companies << company
      game.convert_permanent_train!
      game.permanent_train
    end

    def buy_action(train, price)
      Engine::Action::BuyTrain.new(corporation, train: train, price: price)
    end

    before { reach_buy_train }

    it 'buys from a corporation with a different president' do
      train = seller_train
      expect(seller.owner).not_to eq(corporation.owner)
      expect(step.buyable_trains(corporation)).to include(train)

      step.process_buy_train(buy_action(train, 1))
      expect(train.owner).to eq(corporation)
    end

    it 'accepts any price from 1 up to the cash of the buying corporation' do
      train = seller_train
      cash = corporation.cash
      expect(step.spend_minmax(corporation, train)).to eq([1, cash])

      [0, cash + 1].each do |price|
        expect { step.process_buy_train(buy_action(train, price)) }.to raise_error(Engine::GameError)
      end

      step.process_buy_train(buy_action(train, cash))
      expect(train.owner).to eq(corporation)
      expect(corporation.cash).to eq(0)
    end

    it 'never offers the 2P train' do
      train = seller_permanent_train
      expect(train.owner).to eq(seller)

      expect(step.buyable_trains(corporation)).not_to include(train)
      expect { step.process_buy_train(buy_action(train, 1)) }.to raise_error(Engine::GameError)
    end

    it 'caps a forced purchase from another corporation at face value' do
      train = seller_train
      allow(game).to receive(:must_buy_train?).and_return(true)
      corporation.spend(corporation.cash - 10, game.bank)
      expect(corporation.owner.cash).to be > train.price
      expect(step.spend_minmax(corporation, train)).to eq([1, train.price])

      expect { step.process_buy_train(buy_action(train, train.price + 1)) }.to raise_error(Engine::GameError)
      step.process_buy_train(buy_action(train, train.price))
      expect(train.owner).to eq(corporation)
    end
  end

  describe '4E express trains' do
    let(:express) { game.depot.trains.find { |train| train.name == '4E' } }
    let(:city) { game.hex_by_id('B21').tile.cities.first }
    let(:offboard) { game.hex_by_id('A22').tile.offboards.first }
    let(:other_offboard) { game.hex_by_id('B19').tile.offboards.first }
    let(:town) { Engine::Tile.for('3').towns.first }

    def route_through(stops, train = express)
      double(train: train, phase: game.phase, visited_stops: stops)
    end

    it 'skips towns' do
      stops = [city, town, offboard]

      expect { game.check_distance(route_through(stops), stops, express) }.not_to raise_error
    end

    it 'counts at most 4 cities or offboards' do
      stops = [city, offboard, other_offboard, game.hex_by_id('D31').tile.offboards.first,
               game.hex_by_id('P3').tile.offboards.first]

      expect { game.check_distance(route_through(stops), stops, express) }.to raise_error(Engine::GameError)
    end

    it 'must start and end in a city or offboard' do
      [[city, town], [town, city, offboard]].each do |stops|
        expect { game.check_distance(route_through(stops), stops, express) }
          .to raise_error(Engine::GameError, /must start and end in a city or offboard/)
      end
    end

    it 'does not restrict the ends of other trains' do
      train = game.depot.trains.find { |t| t.name == '3T' }
      stops = [city, town]

      expect { game.check_distance(route_through(stops, train), stops, train) }.not_to raise_error
    end

    it 'doubles the first and last stops' do
      stops = [city, town, offboard]
      ends = city.route_revenue(game.phase, express) + offboard.route_revenue(game.phase, express)

      expect(ends).to be_positive
      expect(game.express_end_revenue(route_through(stops))).to eq(ends)
    end

    it 'does not double stops for other trains' do
      train = game.depot.trains.find { |t| t.name == '5T' }

      expect(game.express_end_revenue(route_through([city, offboard], train))).to eq(0)
    end
  end

  describe 'n+m and nD+m trains' do
    let(:cities) do
      [game.hex_by_id('B21').tile.cities.first] +
        %w[A22 B19 D31 P3].map { |id| game.hex_by_id(id).tile.offboards.first }
    end
    let(:towns) { Array.new(4) { Engine::Tile.for('3').towns.first } }

    def train(name)
      game.depot.trains.find { |t| t.name == name }
    end

    def check(name, stops)
      game.check_distance(double(train: train(name)), stops, train(name))
    end

    it 'allows at most n cities or offboards' do
      { '2+2' => 2, '2+2W' => 2, '3+1' => 3, '2D+2' => 2, '3D+3' => 3 }.each do |name, majors|
        expect { check(name, cities.take(majors)) }.not_to raise_error
        expect { check(name, cities.take(majors + 1)) }.to raise_error(Engine::GameError), name
      end
    end

    it 'fills the remaining stops with towns, which may also use the city slots' do
      expect { check('2+2', cities.take(2) + towns.take(2)) }.not_to raise_error
      expect { check('2+2', cities.take(1) + towns.take(3)) }.not_to raise_error
      expect { check('3+1', cities.take(3) + towns.take(1)) }.not_to raise_error
      expect { check('2+2', cities.take(2) + towns.take(3)) }.to raise_error(Engine::GameError)
    end

    it 'doubles cities and offboards on nD+m trains, but not towns' do
      %w[2D+2 3D+3].each do |name|
        expect(cities.map { |stop| stop.revenue_multiplier(train(name)) }.uniq).to eq([2])
        expect(towns.first.revenue_multiplier(train(name))).to eq(1)
      end
      expect(cities.first.revenue_multiplier(train('2+2'))).to eq(1)
    end
  end

  describe 'home station' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:home) { game.hex_by_id('B21').tile.cities.first }
    let(:elsewhere) { game.hex_by_id('A22').tile.offboards.first }

    def route_through(stops)
      double(corporation: corporation, visited_stops: stops)
    end

    before { home.place_token(corporation, corporation.tokens.first, free: true) }

    it 'requires at least one train to run to or through the home station' do
      expect { game.check_run_routes([route_through([elsewhere, home]), route_through([elsewhere])]) }
        .not_to raise_error
      expect { game.check_run_routes([route_through([elsewhere])]) }
        .to raise_error(Engine::GameError, /home station/)
    end

    it 'accepts a 2P train route as the one running to or through the home station' do
      two_p = route_through([elsewhere, home])
      allow(two_p).to receive(:train).and_return(game.permanent_train)

      expect { game.check_run_routes([two_p, route_through([elsewhere])]) }.not_to raise_error
      expect { game.check_run_routes([two_p]) }.not_to raise_error
    end

    it 'accepts having no routes' do
      expect { game.check_run_routes([]) }.not_to raise_error
    end

    it 'does not flag individual routes while they are being drafted' do
      expect { game.check_route_combination([route_through([elsewhere])]) }.not_to raise_error
    end

    it 'does not flag the combined routes while they are being drafted' do
      route = route_through([elsewhere])
      allow(route).to receive(:revenue).and_return(20)

      expect(game.routes_revenue([route])).to eq(20)
    end

    it 'makes the auto-router skip route combinations that miss the home station' do
      router = Engine::AutoRouter.new(game)
      routes = [route_through([elsewhere]), route_through([elsewhere, home])].map do |route|
        allow(route).to receive_messages(clear_cache!: nil, 'routes=': nil, revenue: 20)
        route
      end

      expect(router.real_revenue(routes.take(1))).to eq(-1)
      expect(router.real_revenue(routes)).to eq(40)
    end

    it 'rejects submitted routes that miss the home station' do
      step = Engine::Game::G1892CT::Step::Route.new(game, game.round)
      action = double(routes: [route_through([elsewhere])])

      expect { step.process_run_routes(action) }.to raise_error(Engine::GameError, /home station/)
    end

    it 'marks the Submit revenue invalid when no route reaches the home station' do
      missing = route_through([elsewhere])
      reaching = route_through([elsewhere, home])
      [missing, reaching].each { |route| allow(route).to receive(:revenue).and_return(20) }

      expect { game.submit_revenue_str([missing], false) }.to raise_error(Engine::GameError, /home station/)
      expect(game.submit_revenue_str([missing, reaching], false)).to eq('40 L')
    end

    it 'explains the home station rule while the drafted routes miss it' do
      drafted = route_through([elsewhere])
      empty = route_through([])
      allow(drafted).to receive(:chains).and_return([double])
      allow(empty).to receive(:chains).and_return([])

      expect(game.train_help(corporation, [], [drafted, empty]))
        .to eq(['At least one train must run to or through the home station (B21). '\
                'To search for routes again, press Clear All, then Auto.'])
      expect(game.train_help(corporation, [], [empty])).to be_empty
    end
  end
end
