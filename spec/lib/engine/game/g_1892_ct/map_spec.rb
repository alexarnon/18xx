# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  describe 'river and ridge borders' do
    let(:builder) { game.corporation_by_id('ENR') }
    let(:player) { game.players.first }
    let(:mtb) { game.company_by_id('Mt&B') }

    before { game.bank.spend(500, builder) }

    it 'declares every border on both hexes with the same type and cost' do
      game.hexes.each do |hex|
        hex.tile.borders.each do |border|
          neighbor = hex.all_neighbors[border.edge]
          mirror = neighbor.tile.borders.find { |b| b.edge == hex.invert(border.edge) }

          expect([mirror&.type, mirror&.cost]).to eq([border.type, border.cost]), "#{hex.id} edge #{border.edge}"
        end
      end
    end

    it 'blocks crossings at rivers and the canal' do
      { 'M18' => [4, 'N17'], 'G22' => [5, 'H23'], 'N9' => [0, 'N11'] }.each do |hex_id, (edge, neighbor_id)|
        hex = game.hex_by_id(hex_id)

        expect(hex.all_neighbors[edge].id).to eq(neighbor_id)
        expect(hex.neighbors[edge]).to be_nil
      end
    end

    it 'draws sea offboards blue and land offboards red' do
      offboards = game.hexes.reject { |hex| hex.tile.offboards.empty? }.group_by { |hex| hex.tile.color }

      expect(offboards.transform_values { |hexes| hexes.map(&:id).sort }).to eq(
        blue: %w[B19 G20 G26 I20 J19 K14 K16 L11 L27 M6 M8],
        red: %w[A22 D31 P27 P3],
      )
    end

    it 'gives the red home cities phased revenue' do
      revenues = %w[N3 P13].to_h { |id| [id, game.hex_by_id(id).tile.cities.map(&:revenue)] }

      expect(revenues).to eq(
        'N3' => [{ yellow: 20, green: 30, brown: 40, black: 30 }],
        'P13' => [{ yellow: 30, green: 40, brown: 50 }],
      )
      expect(game.hex_by_id('P13').tile.cities.first.slots).to eq(2)
    end

    it 'adds plain sea hexes that no land hex can build towards' do
      sea = game.hexes.select { |hex| hex.tile.color == :blue && hex.tile.offboards.empty? }

      expect(sea.size).to eq(52)
      expect(sea.map { |hex| hex.tile.paths }.uniq).to eq([[]])
      expect(game.hexes.flat_map { |hex| hex.neighbors.values } & sea).to be_empty
    end

    it 'keys offboard revenues by the phase colours, black before gray' do
      phase_colors = described_class::PHASES.flat_map { |phase| phase[:tiles] }.uniq
      offboards = game.hexes.flat_map { |hex| hex.tile.offboards }

      expect(offboards.flat_map { |offboard| offboard.revenue.keys }.uniq - phase_colors).to be_empty
      expect(game.hex_by_id('K14').tile.offboards.first.revenue).to eq(yellow: 30, brown: 40, black: 20, gray: 50)
    end

    it 'prints track from the coastal cities and O26 towards their neighbours' do
      { 'L17' => 2, 'L15' => 2, 'O26' => 5 }.each do |hex_id, edge|
        expect(game.hex_by_id(hex_id).tile.paths.flat_map(&:exits)).to eq([edge])
      end
    end

    it 'keeps the printed track when a tile is laid over it' do
      track = Engine::Game::G1892CT::Step::Track.new(game, game.round)
      hex = game.hex_by_id('L17')
      tile = game.tiles.find { |t| t.name == '57' }

      tile.rotate!(2)
      expect(track.old_paths_maintained?(hex, tile)).to be(true)
      tile.rotate!(0)
      expect(track.old_paths_maintained?(hex, tile)).to be(false)
    end

    it 'marks the Hama-Homs link with stubs but no track' do
      hexes = %w[P7 P9].map { |id| game.hex_by_id(id).tile }

      expect(hexes.map { |tile| tile.stubs.map(&:edge) }).to eq([[0], [3]])
      expect(hexes.flat_map(&:paths)).to be_empty
    end

    it 'prints track from edge 1 to the Suez town, worth 10' do
      suez = game.hex_by_id('G24').tile

      expect(suez.stubs).to be_empty
      expect(suez.exits).to eq([1])
      expect(suez.towns.map(&:max_revenue)).to eq([10])
    end

    it 'keeps the Suez track when a tile is laid over it' do
      track = Engine::Game::G1892CT::Step::Track.new(game, game.round)
      hex = game.hex_by_id('G24')
      tile = game.tiles.find { |t| t.name == '4' }

      tile.rotate!(1)
      expect(track.old_paths_maintained?(hex, tile)).to be(true)
      tile.rotate!(0)
      expect(track.old_paths_maintained?(hex, tile)).to be(false)
    end

    it 'requires a tile laid on a stubbed hex to exit through its stubs' do
      { 'P7' => ['57', 0, 1], 'P9' => ['57', 0, 1] }.each do |hex_id, (name, legal, illegal)|
        hex = game.hex_by_id(hex_id)
        tile = game.tiles.find { |t| t.name == name }

        tile.rotate!(legal)
        expect(game.legal_tile_rotation?(nil, hex, tile)).to be(true), hex_id
        tile.rotate!(illegal)
        expect(game.legal_tile_rotation?(nil, hex, tile)).to be(false), hex_id
      end
    end

    it 'prints Alexandria on a white hex with its city, Z label and track' do
      tile = game.hex_by_id('B21').tile

      expect([tile.color, tile.label.to_s, tile.cities.first.revenue[:yellow], tile.exits]).to eq([:white, 'Z', 20, [5]])
    end

    it 'makes the grey desert hexes uncrossable and unbuildable' do
      %w[I28 J29 K30 M28 N29 O28 O30].each do |hex_id|
        hex = game.hex_by_id(hex_id)

        expect([hex.tile.color, hex.tile.paths]).to eq([:gray, []])
        expect(game.tiles.uniq(&:name).none? { |tile| game.upgrades_to?(hex.tile, tile) }).to be(true)
      end
    end

    it 'colours every uncrossable edge blue' do
      borders = game.hexes.flat_map { |hex| hex.tile.borders }.select { |b| b.type == :impassable }

      expect(borders.size).to eq(28)
      expect(borders.map(&:color).uniq).to eq([:blue])
    end

    {
      'river bridge' => [['6', 'N9', 3], ['9', 'N7', 0]],
      'ridge tunnel' => [['9', 'O18', 1], ['7', 'N19', 3]],
    }.each do |crossing, (first_build, crossing_build)|
      it "charges 40 for crossing a #{crossing} once track reaches it from both sides" do
        cash = builder.cash
        build(*first_build)

        expect(builder.cash).to eq(cash)

        build(*crossing_build)

        expect(builder.cash).to eq(cash - 40)
      end

      it "pays the Mt&B owner 10 for a #{crossing} crossing" do
        give_company(mtb, player)
        build(*first_build)
        cash = player.cash
        build(*crossing_build)

        expect(player.cash).to eq(cash + 10)
      end
    end

    it 'pays the Mt&B owner for the tile that completes the crossing, not the first one' do
      give_company(mtb, player)
      cash = player.cash
      build('9', 'N7', 0)

      expect(player.cash).to eq(cash)

      build('6', 'N9', 3)

      expect(player.cash).to eq(cash + 10)
    end

    it 'pays the Mt&B owner nothing for track that does not cross a bridge' do
      give_company(mtb, player)
      cash = player.cash
      build('6', 'N9', 3)

      expect(player.cash).to eq(cash)
    end
  end

  describe 'Z and K tiles' do
    def tile(name)
      game.tiles.find { |t| t.name == name }
    end

    it 'lets Alexandria take each yellow Z tile' do
      alexandria = game.hex_by_id('B21').tile

      expect(%w[291 292 293].map { |name| game.upgrades_to?(alexandria, tile(name)) }).to all(be(true))
    end

    it 'chains Z upgrades from yellow to gray' do
      expect(%w[294 295 296 908].map { |name| game.upgrades_to?(tile('291'), tile(name)) }).to all(be(true))
      expect(%w[297 909].map { |name| game.upgrades_to?(tile('294'), tile(name)) }).to all(be(true))
      expect(%w[297 909].map { |name| game.upgrades_to?(tile(name), tile('290')) }).to all(be(true))
    end

    it 'lets Jerusalem take yellow CTK1 only along its open edges' do
      jerusalem = game.hex_by_id('M18')
      ctk1 = tile('CTK1')
      open_exits = (0..5).map { |r| ctk1.rotate!(r).exits.sort }.uniq.select { |exits| (exits - jerusalem.neighbors.keys).empty? }

      expect(game.upgrades_to?(jerusalem.tile, ctk1)).to be(true)
      expect(open_exits).to eq([[0, 2], [1, 3]])
    end

    it 'chains K upgrades from yellow CTK1 to green' do
      expect(%w[236 237 238].map { |name| game.upgrades_to?(tile('CTK1'), tile(name)) }).to all(be(true))
    end

    it 'chains K upgrades from green through brown CTK2 to gray' do
      expect(%w[236 237 238].map { |name| game.upgrades_to?(tile(name), tile('CTK2')) }).to all(be(true))
      expect(game.upgrades_to?(tile('CTK2'), tile('588'))).to be(true)
      expect(tile('CTK2').exits.sort).to eq(tile('588').exits.sort)
    end

    it 'lets each Haifa tile fit only along its open edges and keep the printed track' do
      haifa = game.hex_by_id('L15')
      fitting = %w[CTH1 CTH2 CTH3 CTH4 CTH5 CTH6].to_h do |name|
        haifa_tile = tile(name)
        exit_sets = (0..5).map { |r| haifa_tile.rotate!(r).exits.sort }.uniq
        [name, exit_sets.select { |exits| (exits - haifa.neighbors.keys).empty? && exits.include?(2) }]
      end

      expect(fitting).to eq(
        'CTH1' => [[2, 4], [0, 2]],
        'CTH2' => [[2, 5]],
        'CTH3' => [[2, 4, 5]],
        'CTH4' => [[0, 2, 5]],
        'CTH5' => [[0, 2, 4, 5]],
        'CTH6' => [[0, 2, 4, 5]],
      )
    end

    it 'copies #4, #58, #141, #142 and #143 as S towns, with a brown K town at 20' do
      copies = { 'CTS1' => '4', 'CTS2' => '58', 'CTS3' => '141', 'CTS4' => '142', 'CTS5' => '143' }

      copies.each do |name, core|
        s_tile = tile(name)
        expect([s_tile.label.to_s, s_tile.exits.sort]).to eq(['S', Engine::Tile.for(core).exits.sort]), name
      end
      expect([tile('CTS6').color, tile('CTS6').exits.sort]).to eq([:brown, [0, 1, 2, 3]])
      expect(tile('CTS6').towns.map { |t| t.revenue[:brown] }).to eq([20])
      expect(%w[CTS1 CTS2 CTS3 CTS4 CTS5 CTS6].map { |name| game.tiles.count { |t| t.name == name } })
        .to eq([1, 2, 1, 2, 1, 1])
    end

    it 'labels Port Sayid and Suez S' do
      expect(%w[G22 G24].map { |id| game.hex_by_id(id).tile.label.to_s }).to eq(%w[S S])
    end

    it 'puts the Suez label in the bottom right corner, leaving the left corner to the DLEg blocker' do
      expect(game.hex_by_id('G24').tile.labels.map(&:loc)).to eq(['5.5'])
    end

    it 'chains S upgrades from yellow to brown' do
      port_sayid = game.hex_by_id('G22').tile

      expect(%w[CTS1 CTS2].map { |name| game.upgrades_to?(port_sayid, tile(name)) }).to all(be(true))
      expect(%w[4 58].map { |name| game.upgrades_to?(port_sayid, tile(name)) }).to all(be(false))
      %w[CTS1 CTS2].product(%w[CTS3 CTS4]).push(%w[CTS2 CTS5]).each do |from, to|
        expect(game.upgrades_to?(tile(from), tile(to))).to be(true), "#{from}->#{to}"
      end
      expect(game.upgrades_to?(tile('CTS1'), tile('CTS5'))).to be(false)
      %w[CTS3 CTS4 CTS5].each { |name| expect(game.upgrades_to?(tile(name), tile('CTS6'))).to be(true), name }
    end

    it 'chains C upgrades from yellow to gray' do
      cairo = game.hex_by_id('D25').tile

      expect(%w[CTC1 CTC2].map { |name| game.upgrades_to?(cairo, tile(name)) }).to all(be(true))
      expect(%w[CTC1 CTC2].map { |name| game.upgrades_to?(tile(name), tile('CTC3')) }).to all(be(true))
      expect(game.upgrades_to?(tile('CTC3'), tile('CTC4'))).to be(true)
      expect(game.upgrades_to?(tile('CTC4'), tile('CTC5'))).to be(true)
    end

    it 'gives brown and gray Cairo five exits' do
      expect(%w[CTC4 CTC5].map { |name| tile(name).exits.sort }).to all(eq([1, 2, 3, 4, 5]))
    end

    it 'chains H upgrades from yellow to gray' do
      haifa = game.hex_by_id('L15').tile

      expect(%w[CTH1 CTH2].map { |name| game.upgrades_to?(haifa, tile(name)) }).to all(be(true))
      expect(%w[CTH3 CTH4].map { |name| game.upgrades_to?(tile('CTH1'), tile(name)) }).to all(be(true))
      expect(%w[CTH3 CTH4].map { |name| game.upgrades_to?(tile('CTH2'), tile(name)) }).to all(be(true))
      expect(%w[CTH3 CTH4].map { |name| game.upgrades_to?(tile(name), tile('CTH5')) }).to all(be(true))
      expect(game.upgrades_to?(tile('CTH5'), tile('CTH6'))).to be(true)
    end

    it 'upgrades Beirut through green CTY1 with two slots' do
      beirut = game.hex_by_id('M12')
      cty1 = tile('CTY1')
      exit_sets = (0..5).map { |r| cty1.rotate!(r).exits.sort }.uniq

      expect(game.upgrades_to?(tile('202'), cty1)).to be(true)
      expect(exit_sets.select { |exits| (exits - beirut.neighbors.keys).empty? }).to eq([[0, 2, 4]])
    end

    it 'upgrades Beirut from green 579 to brown CTY2 on the same exits' do
      expect(game.upgrades_to?(tile('579'), tile('CTY2'))).to be(true)
      expect(tile('CTY2').exits.sort).to eq(tile('579').exits.sort)
    end

    it 'does not let blocking CTY2 replace the two-slot CTY1' do
      expect(game.upgrades_to?(tile('CTY1'), tile('CTY2'))).to be(false)
    end

    it 'finds CTY1 -> CTY2 as the only upgrade in the tile set that would lose city slots' do
      losing = game.tiles.uniq(&:name).combination(2).flat_map { |a, b| [[a, b], [b, a]] }.select do |from, to|
        Engine::Tile::COLORS.index(to.color) == Engine::Tile::COLORS.index(from.color) + 1 &&
          from.label == to.label && !from.cities.empty? && !to.cities.empty? &&
          (0..5).any? { |r| (from.exits - to.exits.map { |e| (e + r) % 6 }).empty? } &&
          game.loses_city_slots?(from, to)
      end

      expect(losing.map { |from, to| "#{from.name}->#{to.name}" }).to eq(['CTY1->CTY2'])
    end

    it 'upgrades Amman from green 207 to brown 801' do
      amman = game.hex_by_id('N17')
      brown = tile('801')
      exit_sets = (0..5).map { |r| brown.rotate!(r).exits.sort }.uniq

      expect(game.upgrades_to?(tile('207'), brown)).to be(true)
      expect(exit_sets.select { |exits| (exits - amman.neighbors.keys).empty? }).to eq([[0, 3, 4, 5]])
    end
  end

  describe 'Cairo and Haifa upgrade costs' do
    let(:builder) { game.corporation_by_id('ENR') }
    let(:player) { game.players.first }
    let(:mtb) { game.company_by_id('Mt&B') }

    def cost_of(tile_name, hex_id)
      cash = builder.cash
      build(tile_name, hex_id)
      cash - builder.cash
    end

    before do
      game.bank.spend(500, builder)
      mtb.owner.companies.delete(mtb) if mtb.owner.respond_to?(:companies)
      mtb.owner = player
      player.companies << mtb
    end

    it 'charges the hex cost, then 40 per Cairo upgrade and 50 from brown to gray, without paying Mt&B' do
      cash = player.cash

      expect(%w[CTC1 CTC3 CTC4 CTC5].map { |name| cost_of(name, 'D25') }).to eq([30, 40, 40, 50])
      expect(player.cash).to eq(cash)
    end

    it 'charges 40 per Haifa lay and pays Mt&B 10 for each one as a mountain cost' do
      cash = player.cash

      expect(%w[CTH1 CTH3 CTH5 CTH6].map { |name| cost_of(name, 'L15') }).to eq([40, 40, 40, 40])
      expect(player.cash).to eq(cash + 40)
    end
  end

  describe 'bridge tiles' do
    def take_all_but_one(name)
      game.tiles.select { |tile| tile.name == name }.drop(1).each { |tile| game.tiles.delete(tile) }
      game.tiles.find { |tile| tile.name == name }
    end

    def close_company(sym)
      game.company_by_id(sym).close!
    end

    {
      '6' => %w[SSSC H25],
      '57' => %w[SSSC H25],
      '115' => %w[SSSC H25],
    }.each do |name, (sym, hex_id)|
      it "keeps the last ##{name} for #{sym} while #{sym} is open" do
        last = take_all_but_one(name)
        hex = game.hex_by_id(hex_id)

        expect(game.upgrades_to?(hex.tile, last)).to be(false)
        expect(game.upgrades_to?(hex.tile, last, selected_company: game.company_by_id(sym))).to be(true)
      end

      it "releases the last ##{name} once #{sym} closes" do
        last = take_all_but_one(name)
        close_company(sym)

        expect(game.upgrades_to?(game.hex_by_id(hex_id).tile, last)).to be(true)
      end
    end

    it 'does not hold back the last #4 or #58 while CdCS and DLEg are open' do
      town_hex = game.hex_by_id('K20')

      expect(%w[4 58].map { |name| game.upgrades_to?(town_hex.tile, take_all_but_one(name)) }).to all(be(true))
    end
  end
end
