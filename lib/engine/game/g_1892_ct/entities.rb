# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Entities
        COMPANIES = [
          {
            name: 'Alexandria Tramway Company',
            value: 50,
            revenue: 10,
            desc: 'Revenue increases to 30 in Brown phase.',
            sym: 'ATCo',
            type: :yellow,
            color: nil,
            meta: { kept_on_elimination: true },
            abilities: [{ type: 'revenue_change', revenue: 30, on_phase: 'D' }],
          },
          {
            name: 'Cairo Tramway Company',
            value: 50,
            revenue: 10,
            desc: 'Owner receives 10 per train taking revenue from Cairo.',
            sym: 'CTCo',
            type: :yellow,
            color: nil,
            meta: { city_private_hex: 'D25', kept_on_elimination: true },
          },
          {
            name: 'Panhellenic Steam Navigation',
            value: 20,
            revenue: 10,
            desc: 'Closes in Black phase. Owning corporation\'s trains gain +10 revenue per port '\
                  '(Alexandria, Beirut, Jaffa, Haifa, Port Sayid).',
            sym: 'PhSN',
            type: :yellow,
            color: nil,
            meta: { kept_on_elimination: true },
            abilities: [
              { type: 'close', on_phase: 'F' },
              { type: 'hex_bonus', owner_type: 'corporation', hexes: %w[B21 M12 L17 L15 G22], amount: 10 },
            ],
          },
          {
            name: '2P Train',
            value: 20,
            revenue: 0,
            desc: 'When held by a corporation in Brown phase, becomes a permanent 2P train. '\
                  'The 2P train does not count towards train limit or train requirement and cannot be sold.',
            sym: '2PT',
            type: :yellow,
            color: nil,
            meta: { kept_on_elimination: true },
          },
          {
            name: 'Beirut Tramway and Lighting Company',
            value: 50,
            revenue: 10,
            desc: 'Owner receives 10 per train taking revenue from Beirut.',
            sym: 'BTLC',
            type: :green,
            color: nil,
            meta: { city_private_hex: 'M12', kept_on_elimination: true },
          },
          {
            name: 'Suez Canal Maintenance Co.',
            value: 30,
            revenue: 10,
            desc: 'No special power.',
            sym: 'SCMC',
            type: :green,
            color: nil,
          },
          {
            name: 'Damascus Tramway and Electricity Company',
            value: 50,
            revenue: 15,
            desc: 'Owner receives 10 per train taking revenue from Damascus.',
            sym: 'DT&E',
            type: :green,
            color: nil,
            meta: { city_private_hex: 'P13', kept_on_elimination: true },
          },
          {
            name: 'Compagnie Universelle du Canal Maritime de Suez',
            value: 100,
            revenue: 0,
            desc: 'Blocks Port Sayid (G22) until closed. When bought, the owner immediately builds a bridge '\
                  '(tile CTS1 or CTS2 crossing the canal) on Port Sayid for free, receives 50 from the bank, '\
                  'then the company closes.',
            sym: 'CdCS',
            type: :green,
            color: nil,
            meta: { purchase_build_refund: 50 },
            abilities: [
              { type: 'blocks_hexes', hexes: ['G22'] },
              {
                type: 'tile_lay',
                hexes: ['G22'],
                tiles: %w[CTS1 CTS2],
                when: 'purchase',
                owner_type: 'player',
                count: 1,
                free: true,
                blocks: true,
              },
            ],
          },
          {
            name: 'Swamp Drainage & Overbuild Specialists',
            value: 20,
            revenue: 10,
            desc: 'Owner receives 10 from the bank whenever any yellow tile is built on a swamp hex.',
            sym: 'SD&O',
            type: :green,
            color: nil,
            meta: { kept_on_elimination: true },
            abilities: [
              { type: 'tile_income', terrain: 'swamp', income: 10, owner_type: 'player' },
              { type: 'tile_income', terrain: 'swamp', income: 10, owner_type: 'corporation' },
            ],
          },
          {
            name: 'Mountain & Bridge Specialists',
            value: 20,
            revenue: 10,
            desc: 'Owner receives 10 from the bank whenever any tile pays a mountain cost (a yellow tile '\
                  'on a mountain hex, or any Haifa upgrade), and whenever any tile pays to cross a river '\
                  'bridge or a ridge tunnel.',
            sym: 'Mt&B',
            type: :green,
            color: nil,
            meta: { kept_on_elimination: true },
            abilities: [
              { type: 'tile_income', terrain: 'mountain', income: 10, owner_type: 'player' },
              { type: 'tile_income', terrain: 'mountain', income: 10, owner_type: 'corporation' },
              { type: 'tile_income', terrain: 'water', income: 10, owner_type: 'player' },
              { type: 'tile_income', terrain: 'water', income: 10, owner_type: 'corporation' },
            ],
          },
          {
            name: 'Deutsche Atlas Linie',
            value: 20,
            revenue: 10,
            desc: 'Closes in Brown phase. Owning corporation\'s trains gain +10 revenue per port visited '\
                  '(Alexandria, Beirut, Jaffa, Haifa).',
            sym: 'DALi',
            type: :green,
            color: nil,
            meta: { kept_on_elimination: true },
            abilities: [
              { type: 'close', on_phase: 'D' },
              { type: 'hex_bonus', owner_type: 'corporation', hexes: %w[B21 M12 L17 L15], amount: 10 },
            ],
          },
          {
            name: '3T/3+1 Train Reserve',
            value: 50,
            revenue: 0,
            desc: 'When bought by a player, reserves a 3T train (a 3+1 train if no 3T is available). '\
                  'When sold to a corporation, it becomes the reserved train, once that train\'s phase has '\
                  'arrived. Does not cause a phase change. Closes in Brown phase if unbought, '\
                  'or when the reserved train would rust.',
            sym: '3TR',
            type: :green,
            color: nil,
          },
          {
            name: 'Dorman Long Egypt Co.',
            value: 100,
            revenue: 0,
            desc: 'Blocks Suez (G24) until closed. When bought, a bridge (tile CTS2 from F25 to H25) is built '\
                  'on Suez for free, the owner receives 50 from the bank, then the company closes.',
            sym: 'DLEg',
            type: :brown,
            color: nil,
            meta: { purchase_build_refund: 50, fixed_purchase_build: { hex: 'G24', tile: 'CTS2', rotation: 5 } },
            abilities: [{ type: 'blocks_hexes', hexes: ['G24'] }],
          },
          {
            name: 'Sinai-Suez Survey Co.',
            value: 50,
            revenue: 0,
            desc: 'Blocks Abu Rudeis (H25) until closed. When bought, the owner immediately lays a yellow '\
                  'city tile (#6, #57 or #115) on Abu Rudeis for free, and an Oil Fields token is placed '\
                  'in its city. The token fills the slot but does not block routes. Then the company closes. '\
                  'Oil Bonus: routes that stop at Abu Rudeis, and routes linked to them by a shared city or town, '\
                  'earn +10 for each stop with the corporation\'s token, and +10 for each of '\
                  'Alexandria, Cairo, Ismailia, Jerusalem, Haifa, Damascus, Tripoli and Amman.',
            sym: 'SSSC',
            type: :brown,
            color: nil,
            meta: { purchase_build_refund: 0 },
            abilities: [
              { type: 'blocks_hexes', hexes: ['H25'] },
              {
                type: 'tile_lay',
                hexes: ['H25'],
                tiles: %w[6 57 115],
                when: 'purchase',
                owner_type: 'player',
                count: 1,
                free: true,
                blocks: true,
              },
            ],
          },
          {
            name: 'Atid Navigation Co.',
            value: 20,
            revenue: 10,
            desc: 'Owning corporation\'s trains gain +10 revenue per port '\
                  '(Alexandria, Jaffa, Haifa, Port Sayid).',
            sym: 'ANCo',
            type: :gray,
            color: nil,
            meta: { kept_on_elimination: true },
            abilities: [
              { type: 'hex_bonus', owner_type: 'corporation', hexes: %w[B21 L17 L15 G22], amount: 10 },
            ],
          },
        ].freeze

        SILENT_PARTNER_COMPANIES = [
          {
            sym: 'SP-Early',
            name: 'Silent Partner (Early)',
            value: 10,
            revenue: 0,
            type: :yellow,
            meta: { silent_partner_advance: 200, silent_partner_cutoff: :green },
            abilities: [{ type: 'no_buy' }],
            desc: 'When won at auction, the winner receives 200 L from the bank. Closes unsold when Green starts. '\
                  'Cannot be sold to a corporation. At game end deduct the greater of 300 L or 10% of the '\
                  'positive score before Silent Partner deductions, rounded down.',
          },
          {
            sym: 'SP-Late',
            name: 'Silent Partner (Late)',
            value: 10,
            revenue: 0,
            type: :brown,
            meta: { silent_partner_advance: 300, silent_partner_cutoff: :black },
            abilities: [{ type: 'no_buy' }],
            desc: 'When won at auction, the winner receives 300 L from the bank. Closes unsold when Black starts. '\
                  'Cannot be sold to a corporation. At game end deduct the greater of 450 L or 10% of the '\
                  'positive score before Silent Partner deductions, rounded down.',
          },
        ].freeze

        CORPORATIONS = [
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'ENR',
            type: :yellow,
            name: 'Egyptian National Railways',
            logo: '1892CT/ENR',
            simple_logo: '1892CT/ENR',
            tokens: [0, 40, 60, 100],
            coordinates: 'B21',
            color: '#d81e3e',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'DHR',
            type: :yellow,
            name: 'Damascus-Hama Railway',
            logo: '1892CT/DHR',
            simple_logo: '1892CT/DHR',
            tokens: [0, 40, 40],
            coordinates: 'P13',
            color: '#0189d1',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'JJR',
            type: :yellow,
            name: 'Jaffa-Jerusalem Railway',
            logo: '1892CT/JJR',
            simple_logo: '1892CT/JJR',
            tokens: [0, 40, 40],
            coordinates: 'L17',
            color: '#f0e000',
            text_color: 'black',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'HJZ',
            type: :brown,
            name: 'Hejaz Railway',
            logo: '1892CT/HJZ',
            simple_logo: '1892CT/HJZ',
            tokens: [0, 40, 40],
            coordinates: 'P13',
            color: '#00a993',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'JVR',
            type: :brown,
            name: 'Jezreel Valley Railway',
            logo: '1892CT/JVR',
            simple_logo: '1892CT/JVR',
            tokens: [0, 40, 40],
            coordinates: 'L15',
            color: '#f48221',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'ER',
            type: :green,
            name: 'Eastern Railway',
            logo: '1892CT/ER',
            simple_logo: '1892CT/ER',
            tokens: [0, 40, 40],
            coordinates: 'N3',
            color: '#6f533e',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'TSL',
            type: :green,
            name: 'Tripoli-Saida Line',
            logo: '1892CT/TSL',
            simple_logo: '1892CT/TSL',
            tokens: [0, 40, 40],
            coordinates: 'N9',
            color: '#7b3ea3',
          },
          {
            float_percent: 20,
            max_ownership_percent: 100,
            sym: 'PR',
            type: :gray,
            name: 'Palestine Railways',
            logo: '1892CT/PR',
            simple_logo: '1892CT/PR',
            tokens: [0, 40, 40],
            coordinates: 'L15',
            color: '#37383a',
          },
          {
            sym: 'BIO',
            type: :bank,
            name: 'Banque Imperiale Ottomane',
            logo: '1892CT/BIO',
            simple_logo: '1892CT/BIO',
            tokens: [],
            shares: [10, 10, 10, 10, 10, 10, 10, 10, 10, 10],
            floatable: false,
            max_ownership_percent: 100,
            color: 'antiqueWhite',
            text_color: 'black',
          },
        ].freeze

        DESTINATIONS = {
          'ENR' => %w[D25 G24],
          'DHR' => %w[P3 P9],
          'JJR' => %w[I22 M18],
          'ER' => %w[L25 N21],
          'TSL' => %w[P3 M12],
          'HJZ' => %w[N17 P27],
          'JVR' => %w[O14 M18],
          'PR' => %w[L17 G22],
        }.freeze

        OPTIONAL_PRIVATE_GROUPS = {
          optional_1: %w[ATCo 2PT SD&O Mt&B 3TR],
          optional_2: %w[PhSN DALi ANCo],
        }.freeze
      end
    end
  end
end
