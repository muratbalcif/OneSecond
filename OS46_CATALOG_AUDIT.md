# OS46 Catalog Audit

Source of truth: `data/game_rules.tres`. The backend catalog (`backend/src/admin/live-config.ts`) is compared with it by `backend/test/os43-admin.test.cjs`.

| | Before | After |
|---|---|---|
| Registered and playable | 58 | 83 |
| Placeholders | 0 | 0 |
| Distinct mechanics | 41 | 66 |
| Player categories in use | 7 (no language games) | 8 |

## What the normalized entry holds

`MiniGameDefinition`: permanent id, player category (`family`), core mechanic, unlock level, shortest duration (and a longer one for Hard/Expert), modes, recommended experience profiles, colour and input requirements, scene (generator and validator). Titles, objectives and failure reasons are EN/TR messages. The old `category` field is unchanged because records, missions and Category Master use it as a key.

## Category distribution

| Category | Existing | New | Total |
|---|---|---|---|
| Reflex | 14 | 1 | 15 |
| Memory | 8 | 2 | 10 |
| Attention | 14 | 5 | 19 |
| Logic | 5 | 2 | 7 |
| Mathematics | 7 | 3 | 10 |
| Spatial | 4 | 3 | 7 |
| Language | 0 | 5 | 5 |
| Coordination | 6 | 4 | 10 |

## Duplicate mechanics

No game was removed: ids and progress are permanent. Thirteen mechanics are shared by 30 existing games; each group now counts as **one** mechanic, so two of them can never follow each other.

| Mechanic | Games |
|---|---|
| compare size | largest_shape, smallest_shape, visual_trap |
| stop in zone | perfect_timing, stop_the_bar, precision_stop |
| word / color conflict | color_conflict, color_conflict_pro, word_color_match |
| ordered tap | sequence_tap, number_hunt, target_sequence |
| odd one out | odd_shape, arrow_hunt |
| catch moving | moving_target, catch_falling |
| recall one | color_memory, number_memory |
| calculate | quick_math, math_chain |
| avoid obstacle | escape_gap, dodge_obstacle |
| mental rotation | mirror_match, rotating_shapes |
| sort by swipe | sort_left_right, opposite_color_side |
| match conditions | double_rule, logic_grid |
| recall order | path_memory, reverse_memory |

Each of the 25 new games has a mechanic no other game has. Candidates from the specification that repeated an existing mechanic were not built.

## New games

| ID | EN / TR | Category | Mechanic | Unlock level | Min s (hard) |
|---|---|---|---|---|---|
| `hidden_objects` | Hidden Objects / Gizli Nesneler | attention | multi search | 2 | 2 (3) |
| `more_dots` | More Dots / Hangisi Çok? | attention | compare quantity | 1 | 1 |
| `multi_tracker` | Multi Tracker / Çoklu Takip | attention | track objects | 4 | 3 |
| `spot_difference` | Spot the Difference / Farkı Bul | attention | compare scenes | 1 | 1 (2) |
| `tangled_lines` | Tangled Lines / Karışık Çizgiler | attention | trace line | 2 | 1 (2) |
| `alternating_targets` | Alternating Targets / Sağ Sol | coordination | alternate tap | 1 | 1 (3) |
| `rhythm_tap` | Follow the Rhythm / Ritmi Yakala | coordination | keep rhythm | 3 | 3 |
| `swipe_combo` | Swipe Combo / Kaydırma Kombosu | coordination | swipe chain | 1 | 2 (3) |
| `trace_path` | Moving Path / Yolu Çiz | coordination | trace path | 1 | 2 (3) |
| `missing_letter` | Missing Letter / Eksik Harf | language | complete word | 1 | 1 |
| `odd_word` | Odd Word Out / Farklı Kelime | language | group words | 1 | 1 (2) |
| `real_word` | Fast Vocabulary / Doğru Kelime | language | recognize word | 1 | 1 |
| `word_opposites` | Word Opposites / Zıt Anlam | language | opposite word | 2 | 1 (2) |
| `word_scramble` | Word Scramble / Harf Karmaşası | language | spell word | 3 | 4 (5) |
| `balance_scale` | Balance Scale / Terazi | logic | order by weight | 1 | 1 (3) |
| `gear_train` | Gear Train / Dişliler | logic | follow chain | 2 | 1 (2) |
| `closest_number` | Closest Number / En Yakın Sayı | math | estimate | 1 | 1 |
| `dice_total` | Dice Total / Zar Toplamı | math | add visually | 1 | 1 (2) |
| `make_sum` | Make the Sum / Toplamı Bul | math | find pair sum | 2 | 2 (3) |
| `linked_memory` | Linked Memory / Eşli Hafıza | memory | recall pairs | 2 | 1 |
| `missing_object` | What Is Missing? / Ne Eksik? | memory | recall absent | 1 | 1 |
| `pop_all` | Pop Them All / Hepsini Patlat | reflex | clear targets | 1 | 1 (2) |
| `block_count` | Count the Blocks / Küpleri Say | spatial | count volume | 2 | 1 (2) |
| `map_route` | Map Route / Rota | spatial | follow route | 1 | 1 (3) |
| `turn_compass` | Direction Challenge / Yön Bul | spatial | rotate heading | 2 | 1 (2) |

## Existing games

| ID | EN / TR | Category | Mechanic | Unlock level | Min s (hard) |
|---|---|---|---|---|---|
| `arrow_hunt` | Arrow Hunt / Ok Avı | attention | odd one out | 3 | 1 |
| `color_choice` | Color Choice / Renk Seçimi | attention | pick attribute | 1 | 1 |
| `color_conflict` | Color Conflict / Renk Çatışması | attention | word color conflict | 4 | 1 |
| `color_conflict_pro` | Colour Conflict Pro / Renk Çatışması Pro | attention | word color conflict | 4 | 2 |
| `fake_target` | Fake Target / Sahte Hedef | attention | moving decoy | 4 | 1 |
| `largest_shape` | Largest Shape / En Büyük Şekil | attention | compare size | 1 | 1 |
| `number_hunt` | Number Hunt / Sayı Avı | attention | ordered tap | 3 | 3 |
| `odd_shape` | Odd Shape / Farklı Şekil | attention | odd one out | 1 | 1 |
| `opposite_color_side` | Color Sides / Renk Tarafları | attention | sort by swipe | 3 | 1 |
| `shadow_match` | Shadow Match / Gölge Eşleştir | attention | match outline | 2 | 1 |
| `smallest_shape` | Smallest Shape / En Küçük Şekil | attention | compare size | 1 | 1 |
| `sort_left_right` | Sort Left/Right / Sağa Sola Ayır | attention | sort by swipe | 3 | 1 |
| `visual_trap` | Visual Trap / Görsel Tuzak | attention | compare size | 3 | 1 |
| `word_color_match` | Word Color Match / Kelime Renk Eşleşmesi | attention | word color conflict | 3 | 1 |
| `drag_to_target` | Drag to Target / Hedefe Sürükle | coordination | drag to place | 2 | 1 |
| `dual_focus` | Dual Focus / Çift Odak | coordination | watch two | 5 | 3 |
| `gravity_switch` | Gravity Switch / Yerçekimi | coordination | steer object | 4 | 1 |
| `multi_touch` | Multi Touch / Çoklu Dokunuş | coordination | two finger touch | 3 | 1 |
| `sequence_tap` | Sequence Tap / Sıralı Dokunuş | coordination | ordered tap | 3 | 1 |
| `target_sequence` | Target Sequence / Hedef Sırası | coordination | ordered tap | 5 | 2 |
| `double_rule` | Double Rule / Çift Kural | logic | match conditions | 3 | 2 |
| `logic_grid` | Logic Grid / Mantık Izgarası | logic | match conditions | 5 | 3 |
| `missing_pattern` | Missing Pattern / Eksik Desen | logic | continue pattern | 3 | 2 |
| `rule_switch` | Rule Switch / Kural Değişimi | logic | switch rule | 5 | 1 |
| `symbol_decoder` | Symbol Decoder / Sembol Çözücü | logic | decode symbols | 4 | 3 |
| `biggest_number` | Biggest Number / En Büyük Sayı | math | compare numbers | 2 | 1 |
| `count_objects` | Count Objects / Nesne Say | math | count objects | 2 | 1 |
| `even_odd` | Even or Odd / Tek mi Çift mi | math | parity | 2 | 1 |
| `math_chain` | Math Chain / İşlem Zinciri | math | calculate | 4 | 3 |
| `missing_number` | Missing Number / Eksik Sayı | math | number sequence | 3 | 1 |
| `quick_math` | Quick Math / Hızlı Matematik | math | calculate | 3 | 1 |
| `true_false` | True or False / Doğru mu Yanlış mı | math | judge statement | 3 | 1 |
| `color_memory` | Color Memory / Renk Hafızası | memory | recall one | 3 | 1 |
| `count_flashes` | Count Flashes / Işıkları Say | memory | count events | 3 | 1 |
| `find_pair` | Find the Pair / Eşini Bul | memory | find same | 3 | 1 |
| `memory_grid` | Memory Grid / Hafıza Izgarası | memory | recall cells | 3 | 2 |
| `number_memory` | Number Memory / Sayı Hafızası | memory | recall one | 3 | 1 |
| `path_memory` | Path Memory / Yol Hafızası | memory | recall order | 4 | 3 |
| `reverse_memory` | Reverse Memory / Ters Hafıza | memory | recall order | 4 | 3 |
| `which_changed` | Which Changed / Hangisi Değişti | memory | detect change | 3 | 1 |
| `catch_falling` | Catch Falling / Düşeni Yakala | reflex | catch moving | 2 | 1 |
| `dodge_obstacle` | Dodge Obstacle / Engelden Kaç | reflex | avoid obstacle | 3 | 1 |
| `dont_tap` | Don't Tap / Dokunma | reflex | hold back | 1 | 1 |
| `double_tap` | Double Tap / Çift Dokunuş | reflex | repeat tap | 1 | 1 |
| `escape_gap` | Escape Gap / Güvenli Boşluk | reflex | avoid obstacle | 3 | 1 |
| `flash_target` | Flash Target / Işıklı Hedef | reflex | wait for signal | 2 | 1 |
| `hold_release` | Hold & Release / Tut ve Bırak | reflex | hold and release | 3 | 1 |
| `moving_target` | Moving Target / Hareketli Hedef | reflex | catch moving | 3 | 1 |
| `perfect_timing` | Perfect Timing / Kusursuz Zamanlama | reflex | stop in zone | 3 | 1 |
| `precision_stop` | Precision Stop / Hassas Durdurma | reflex | stop in zone | 5 | 2 |
| `reverse_swipe` | Reverse Swipe / Ters Kaydırma | reflex | swipe opposite | 4 | 1 |
| `stop_the_bar` | Stop the Bar / Çubuğu Durdur | reflex | stop in zone | 3 | 1 |
| `swipe_direction` | Swipe Direction / Kaydırma Yönü | reflex | swipe shown | 1 | 1 |
| `tap_target` | Tap Target / Hedefe Dokun | reflex | single tap | 1 | 1 |
| `follow_the_eyes` | Follow the Eyes / Gözleri Takip Et | spatial | read direction | 2 | 1 |
| `mirror_match` | Mirror Match / Ayna Eşleşmesi | spatial | mental rotation | 3 | 1 |
| `missing_piece` | Missing Piece / Eksik Parça | spatial | complete shape | 3 | 1 |
| `rotating_shapes` | Rotating Shapes / Dönen Şekiller | spatial | mental rotation | 4 | 2 |
