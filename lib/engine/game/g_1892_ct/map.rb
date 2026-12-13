# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Map
        TILES = {
          '3' => 4,
          '4' => 7,
          '6' => 5,
          '7' => 8,
          '8' => 12,
          '9' => 12,
          '12' => 3,
          '13' => 3,
          '14' => 5,
          '15' => 5,
          '16' => 4,
          '17' => 4,
          '18' => 4,
          '19' => 4,
          '20' => 4,
          '21' => 4,
          '22' => 4,
          '38' => 5,
          '44' => 3,
          '45' => 3,
          '46' => 3,
          '47' => 3,
          '51' => 3,
          '57' => 5,
          '58' => 7,
          '70' => 2,
          '115' => 2,
          '141' => 7,
          '142' => 7,
          '143' => 7,
          '144' => 4,
          '145' => 5,
          '146' => 5,
          '147' => 5,
          '148' => 1,
          '202' => 3,
          '203' => 5,
          '205' => 3,
          '206' => 3,
          '207' => 3,
          '236' => 1,
          '237' => 1,
          '238' => 1,
          '290' => {
            'count' => 1,
            'color' => 'gray',
            'code' => 'city=revenue:70,slots:3;label=Z;'\
                      'path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;path=a:4,b:_0',
          },
          '291' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:40;path=a:0,b:_0;path=a:1,b:_0;label=Z',
          },
          '292' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:40;path=a:0,b:_0;path=a:2,b:_0;label=Z',
          },
          '293' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:40;path=a:0,b:_0;path=a:3,b:_0;label=Z',
          },
          '294' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:50,slots:2;path=a:0,b:_0;path=a:1,b:_0;path=a:3,b:_0;path=a:4,b:_0;label=Z',
          },
          '295' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:50,slots:2;path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;label=Z',
          },
          '296' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:50,slots:2;path=a:0,b:_0;path=a:2,b:_0;path=a:3,b:_0;path=a:4,b:_0;label=Z',
          },
          '297' => {
            'count' => 1,
            'color' => 'brown',
            'code' => 'city=revenue:60,slots:3;label=Z;'\
                      'path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;path=a:4,b:_0',
          },
          '445' => 5,
          '448' => 6,
          '449' => 6,
          '450' => 6,
          '455' => 2,
          '576' => 2,
          '577' => 2,
          '578' => 3,
          '579' => 2,
          '588' => {
            'count' => 1,
            'color' => 'gray',
            'code' => 'city=revenue:60,slots:2;path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;label=K',
          },
          '611' => 2,
          '619' => 2,
          '625' => 3,
          '626' => 3,
          '627' => 2,
          '628' => 2,
          '629' => 1,
          '838' => {
            'count' => 2,
            'color' => 'gray',
            'code' => 'town=revenue:20;path=a:0,b:_0;path=a:1,b:_0;path=a:3,b:_0;path=a:4,b:_0',
          },
          '801' => 1,
          '908' => 1,
          '909' => 1,
          '911' => 2,
          '915' => 1,
          'CTC1' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:20;path=a:1,b:_0;path=a:5,b:_0;label=C;upgrade=cost:40',
          },
          'CTC2' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:20;path=a:2,b:_0;path=a:5,b:_0;label=C;upgrade=cost:40',
          },
          'CTC3' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:40;path=a:1,b:_0;path=a:2,b:_0;path=a:5,b:_0;label=C;upgrade=cost:40',
          },
          'CTC4' => {
            'count' => 1,
            'color' => 'brown',
            'code' => 'city=revenue:60,slots:2;label=C;upgrade=cost:50;'\
                      'path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;path=a:4,b:_0;path=a:5,b:_0',
          },
          'CTC5' => {
            'count' => 1,
            'color' => 'gray',
            'code' => 'city=revenue:80,slots:3;label=C;'\
                      'path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;path=a:4,b:_0;path=a:5,b:_0',
          },
          'CTH1' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:20,slots:2;path=a:2,b:_0;path=a:4,b:_0;label=H;'\
                      'upgrade=cost:40,terrain:mountain',
          },
          'CTH2' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:20,slots:2;path=a:2,b:_0;path=a:5,b:_0;label=H;'\
                      'upgrade=cost:40,terrain:mountain',
          },
          'CTH3' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:30,slots:2;path=a:2,b:_0;path=a:4,b:_0;path=a:5,b:_0;label=H;'\
                      'upgrade=cost:40,terrain:mountain',
          },
          'CTH4' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:30,slots:2;path=a:0,b:_0;path=a:2,b:_0;path=a:5,b:_0;label=H;'\
                      'upgrade=cost:40,terrain:mountain',
          },
          'CTH5' => {
            'count' => 1,
            'color' => 'brown',
            'code' => 'city=revenue:50,slots:3;label=H;upgrade=cost:40,terrain:mountain;'\
                      'path=a:0,b:_0;path=a:2,b:_0;path=a:4,b:_0;path=a:5,b:_0',
          },
          'CTH6' => {
            'count' => 1,
            'color' => 'gray',
            'code' => 'city=revenue:70,slots:3;path=a:0,b:_0;path=a:2,b:_0;path=a:4,b:_0;path=a:5,b:_0;label=H',
          },
          'CTK1' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'city=revenue:20;path=a:0,b:_0;path=a:2,b:_0;label=K',
          },
          'CTK2' => {
            'count' => 1,
            'color' => 'brown',
            'code' => 'city=revenue:50,slots:2;path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;label=K',
          },
          'CTS1' => {
            'count' => 1,
            'color' => 'yellow',
            'code' => 'town=revenue:10;path=a:0,b:_0;path=a:_0,b:3;label=S',
          },
          'CTS2' => {
            'count' => 2,
            'color' => 'yellow',
            'code' => 'town=revenue:10;path=a:0,b:_0;path=a:_0,b:2;label=S',
          },
          'CTS3' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'town=revenue:10;path=a:0,b:_0;path=a:3,b:_0;path=a:1,b:_0;label=S',
          },
          'CTS4' => {
            'count' => 2,
            'color' => 'green',
            'code' => 'town=revenue:10;path=a:0,b:_0;path=a:5,b:_0;path=a:3,b:_0;label=S',
          },
          'CTS5' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'town=revenue:10;path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;label=S',
          },
          'CTS6' => {
            'count' => 1,
            'color' => 'brown',
            'code' => 'town=revenue:20;path=a:0,b:_0;path=a:1,b:_0;path=a:2,b:_0;path=a:3,b:_0;label=S',
          },
          'CTY1' => {
            'count' => 1,
            'color' => 'green',
            'code' => 'city=revenue:40,slots:2;path=a:0,b:_0;path=a:2,b:_0;path=a:4,b:_0;label=Y',
          },
          'CTY2' => {
            'count' => 1,
            'color' => 'brown',
            'code' => 'city=revenue:50;path=a:0,b:_0;path=a:2,b:_0;path=a:4,b:_0;label=Y',
          },
        }.freeze

        LOCATION_NAMES = {
          'A22' => 'Tripoli / North Africa',
          'B21' => 'Alexandria',
          'C28' => 'Faiyum',
          'D23' => 'Tanta',
          'D25' => 'Cairo',
          'D29' => 'El Wasta',
          'D31' => 'Upper Egypt',
          'E24' => 'Zagazig',
          'F23' => 'Ismailia',
          'G22' => 'Port Sayid',
          'G24' => 'Suez',
          'H25' => 'Abu Rudeis',
          'I22' => 'El Arish',
          'I24' => 'Nakhl',
          'K20' => 'Gaza',
          'L15' => 'Haifa',
          'L17' => 'Jaffa',
          'L25' => 'Aqaba',
          'M12' => 'Beirut',
          'M16' => 'Jenin',
          'M18' => 'Jerusalem',
          'M20' => 'Hebron',
          'N3' => 'Alexandretta',
          'N5' => 'Latakia',
          'N9' => 'Tripoli',
          'N17' => 'Amman',
          'N21' => "Ma'an",
          'O8' => 'Akkari',
          'O12' => 'Rayak',
          'O14' => 'Deraa',
          'O16' => 'Irbid',
          'P3' => 'Aleppo',
          'P7' => 'Hama',
          'P9' => 'Homs',
          'P13' => 'Damascus',
          'P27' => 'Medina',
        }.freeze

        HEXES = {
          white: {
            %w[C22 E22 O4 F25] => '',
            %w[B23 C24 C26 E26 E28 F27 F29 H21 I26 J21
               J23 J25 K22 K24 L21 L23 N25 N27 O20 O22 O24] => 'upgrade=cost:20,terrain:desert',
            %w[C20 D19 D21 D27 E20 F21 L19] => 'upgrade=cost:50,terrain:swamp',
            %w[J27 K26 M24 M26 P5] => 'upgrade=cost:40,terrain:mountain',
            ['K28'] => 'upgrade=cost:60,terrain:mountain',
            %w[C28 F23] => 'city=revenue:0;upgrade=cost:20,terrain:desert',
            ['O26'] => 'city=revenue:0;path=a:5,b:_0;upgrade=cost:20,terrain:desert',
            %w[O14 H25 N5] => 'city=revenue:0',
            ['B21'] => 'city=revenue:20;label=Z;path=a:5,b:_0',
            ['L17'] => 'city=revenue:0;path=a:2,b:_0',
            ['P7'] => 'city=revenue:0;stub=edge:0',
            ['D25'] => 'city=revenue:0;label=C;upgrade=cost:30',
            ['L15'] => 'city=revenue:0,slots:2;path=a:2,b:_0;label=H;upgrade=cost:40,terrain:mountain',
            %w[K20 L25 D29] => 'town=revenue:0',
            %w[I22 I24 E24] => 'town=revenue:0;upgrade=cost:20,terrain:desert',
            %w[D23 K18] => 'town=revenue:0;upgrade=cost:50,terrain:swamp',
            ['G22'] => 'town=revenue:0;label=S;'\
                       'border=edge:0,type:impassable,color:blue;border=edge:5,type:impassable,color:blue',
            ['G24'] => 'town=revenue:0;label=label:S,loc:5.5;stub=edge:1;'\
                       'border=edge:3,type:impassable,color:blue;border=edge:4,type:impassable,color:blue',
            ['H23'] => 'upgrade=cost:20,terrain:desert;'\
                       'border=edge:1,type:impassable,color:blue;border=edge:2,type:impassable,color:blue',
            ['M12'] => 'city=revenue:0;label=Y;border=edge:0,type:water,cost:40;border=edge:5,type:impassable,color:blue',
            ['M14'] => 'town=revenue:0;upgrade=cost:40,terrain:mountain;'\
                       'border=edge:3,type:water,cost:40;border=edge:5,type:impassable,color:blue',
            ['M16'] => 'town=revenue:0;upgrade=cost:50,terrain:swamp;'\
                       'border=edge:4,type:water,cost:40;border=edge:5,type:impassable,color:blue',
            ['M18'] => 'city=revenue:0;label=K;upgrade=cost:60,terrain:mountain;'\
                       'border=edge:4,type:impassable,color:blue;border=edge:5,type:impassable,color:blue',
            ['M20'] => 'town=revenue:0;upgrade=cost:20,terrain:mountain;'\
                       'border=edge:4,type:impassable,color:blue;border=edge:5,type:mountain,cost:60',
            ['M22'] => 'upgrade=cost:20,terrain:desert;border=edge:4,type:mountain,cost:60;border=edge:5,type:mountain,cost:40',
            ['N11'] => 'upgrade=cost:60,terrain:mountain;'\
                       'border=edge:3,type:impassable,color:blue;border=edge:5,type:impassable,color:blue',
            ['N13'] => 'upgrade=cost:40,terrain:mountain;border=edge:2,type:impassable,color:blue',
            ['N15'] => 'border=edge:1,type:water,cost:40;border=edge:2,type:impassable,color:blue',
            ['N17'] => 'city=revenue:0;label=Y;'\
                       'border=edge:1,type:impassable,color:blue;border=edge:2,type:impassable,color:blue;'\
                       'border=edge:4,type:mountain,cost:40',
            ['N19'] => 'border=edge:1,type:impassable,color:blue;'\
                       'border=edge:2,type:impassable,color:blue;border=edge:4,type:mountain,cost:40',
            ['N21'] => 'town=revenue:0;border=edge:1,type:mountain,cost:60;border=edge:2,type:mountain,cost:60',
            ['N23'] => 'border=edge:2,type:mountain,cost:40',
            ['N7'] => 'border=edge:0,type:water,cost:40;border=edge:4,type:impassable,color:blue',
            ['N9'] => 'city=revenue:0;border=edge:0,type:impassable,color:blue;border=edge:3,type:water,cost:40',
            ['O10'] => 'upgrade=cost:80,terrain:mountain;'\
                       'border=edge:0,type:water,cost:40;border=edge:3,type:impassable,color:blue',
            ['O12'] => 'town=revenue:0;upgrade=cost:40,terrain:mountain;'\
                       'border=edge:2,type:impassable,color:blue;border=edge:3,type:water,cost:40',
            ['O16'] => 'town=revenue:0;border=edge:1,type:mountain,cost:40',
            ['O18'] => 'border=edge:1,type:mountain,cost:40',
            ['O6'] => 'border=edge:0,type:impassable,color:blue;border=edge:1,type:impassable,color:blue',
            ['O8'] => 'town=revenue:0;upgrade=cost:40,terrain:mountain;'\
                      'border=edge:0,type:impassable,color:blue;border=edge:3,type:impassable,color:blue;'\
                      'border=edge:5,type:water,cost:40',
            ['P9'] => 'city=revenue:0;stub=edge:3;border=edge:2,type:water,cost:40',
          },
          gray: {
            %w[I28 J29 K30 M28 N29 O28 O30] => '',
          },
          blue: {
            %w[A16 A18 A20 B15 B17 C14 C16 C18 D15 D17 E14 E16 E18 F13 F15 F17 F19 G12
               G14 G16 G18 G28 G30 H13 H15 H17 H19 H27 H29 I12 I14 I16 I18 I30 J9
               J11 J13 J15 J17 K6 K8 K10 K12 L3 L5 L7 L9 L13 L29 M4
               M10 M30] => '',
            ['B19'] => 'offboard=revenue:yellow_20|green_30|brown_40|black_50;path=a:0,b:_0',
            ['G20'] => 'offboard=revenue:yellow_30|green_40|brown_50;path=a:0,b:_0',
            ['G26'] => 'offboard=revenue:black_10|gray_40;path=a:4,b:_0',
            ['I20'] => 'offboard=revenue:yellow_10|black_20|gray_10;path=a:0,b:_0',
            ['J19'] => 'offboard=revenue:yellow_10|green_30|black_0|gray_20;path=a:5,b:_0',
            ['K14'] => 'offboard=revenue:yellow_30|brown_40|black_20|gray_50;path=a:5,b:_0',
            ['K16'] => 'offboard=revenue:yellow_20|green_30|black_10|gray_40;path=a:5,b:_0',
            ['L11'] => 'offboard=revenue:yellow_30|brown_50|black_10|gray_50;path=a:5,b:_0',
            ['L27'] => 'offboard=revenue:yellow_10|brown_20;path=a:3,b:_0',
            ['M6'] => 'offboard=revenue:yellow_10|gray_20;path=a:4,b:_0',
            ['M8'] => 'offboard=revenue:yellow_20|black_10|gray_30;path=a:5,b:_0',
          },
          red: {
            ['A22'] => 'offboard=revenue:yellow_20|black_30|gray_50;path=a:4,b:_0;path=a:5,b:_0',
            ['D31'] => 'offboard=revenue:yellow_20|green_30|black_40|gray_50;path=a:3,b:_0',
            ['N3'] => 'city=revenue:0;offboard=revenue:yellow_20|green_30|brown_40|black_30;path=a:0,b:_0',
            ['P3'] => 'offboard=revenue:yellow_20|green_30|brown_50|black_40;path=a:1,b:_0',
            ['P13'] => 'city=revenue:0,slots:2;offboard=revenue:yellow_30|green_40|brown_50;path=a:2,b:_0',
            ['P27'] => 'offboard=revenue:yellow_10|brown_50|black_40|gray_20;path=a:2,b:_0',
          },
        }.freeze

        LAYOUT = :flat

        CANAL_CROSSINGS = {
          'G22' => { west: [1, 2], east: [4] },
        }.freeze

        DESTINATION_ICON_LOCATIONS = {
          'M18' => { 'JJR' => '1.5' },
        }.freeze
      end
    end
  end
end
