import { validateCompetitionPolicy } from '../config/competition-policy';
import { FEATURES, type Feature } from '../common/features';
import { AD_REWARD_RULES, CURRENCY_REWARDS_PER_DAY } from '../monetization/admob-ssv';
import { CATALOG, FREE_TEXT_TYPES } from '../notifications/catalog';
import { DAILY_COMPLETION_SC, DAILY_STREAK_MILESTONES } from '../challenges/daily-rewards';
import { DUEL_REWARDS } from '../social/duel-rewards';

/**
 * OS-43A runtime-safe configuration schemas. Pure functions: validate(payload) → errors[].
 * Live config is data, never code: no scripts, URLs or expressions are accepted anywhere.
 */
export const LIVE_DOMAINS = ['minigames', 'ads', 'flags', 'bots', 'ai', 'notifications', 'templates', 'economy'] as const;
export type LiveDomain = typeof LIVE_DOMAINS[number];

/** Registered mini-games (data/game_rules.tres). tests/os43-admin.test.cjs keeps this list in step with the Godot file. */
export const MINIGAME_IDS = [
  'alternating_targets', 'arrow_hunt', 'balance_scale', 'biggest_number', 'block_count', 'catch_falling',
  'closest_number', 'color_choice', 'color_conflict', 'color_conflict_pro', 'color_memory', 'count_flashes',
  'count_objects', 'dice_total', 'dodge_obstacle', 'dont_tap', 'double_rule', 'double_tap', 'drag_to_target',
  'dual_focus', 'escape_gap', 'even_odd', 'fake_target', 'find_pair', 'flash_target', 'follow_the_eyes',
  'gear_train', 'gravity_switch', 'hidden_objects', 'hold_release', 'largest_shape', 'linked_memory', 'logic_grid',
  'make_sum', 'map_route', 'math_chain', 'memory_grid', 'mirror_match', 'missing_letter', 'missing_number',
  'missing_object', 'missing_pattern', 'missing_piece', 'more_dots', 'moving_target', 'multi_touch',
  'multi_tracker', 'number_hunt', 'number_memory', 'odd_shape', 'odd_word', 'opposite_color_side', 'path_memory',
  'perfect_timing', 'pop_all', 'precision_stop', 'quick_math', 'real_word', 'reverse_memory', 'reverse_swipe',
  'rhythm_tap', 'rotating_shapes', 'rule_switch', 'sequence_tap', 'shadow_match', 'smallest_shape',
  'sort_left_right', 'spot_difference', 'stop_the_bar', 'swipe_combo', 'swipe_direction', 'symbol_decoder',
  'tangled_lines', 'tap_target', 'target_sequence', 'trace_path', 'true_false', 'turn_compass', 'visual_trap',
  'which_changed', 'word_color_match', 'word_opposites', 'word_scramble',
] as const;
/** Defaults from data/game_rules.tres (kept in step by test) plus display names for Studio. Live overrides merge over these. */
/** OS46 catalog revision; bump when games or their metadata change. Competitive play uses its own server catalog. */
export const MINIGAME_CATALOG_VERSION = 'os46-1';
/** OS45 mechanics: shortest playable round per game (others accept 1 s). Admin durations may never go below it. */
export const MINIGAME_MIN_DURATION_MS: Partial<Record<typeof MINIGAME_IDS[number], number>> = {
  color_conflict_pro: 2000,
  double_rule: 2000,
  dual_focus: 3000,
  fake_target: 1000,
  hidden_objects: 2000,
  logic_grid: 3000,
  make_sum: 2000,
  math_chain: 3000,
  memory_grid: 2000,
  missing_pattern: 2000,
  multi_tracker: 3000,
  number_hunt: 3000,
  path_memory: 3000,
  precision_stop: 2000,
  reverse_memory: 3000,
  rhythm_tap: 3000,
  rotating_shapes: 2000,
  swipe_combo: 2000,
  symbol_decoder: 3000,
  target_sequence: 2000,
  trace_path: 2000,
  visual_trap: 1000,
  word_scramble: 4000,
};
export const MINIGAME_CATALOG: Record<typeof MINIGAME_IDS[number], { category: string; family: string; mechanic: string; min_difficulty: number; name: { en: string; tr: string } }> = {
  arrow_hunt: { category: 'attention', family: 'attention', mechanic: 'odd_one_out', min_difficulty: 3, name: { en: 'Arrow Hunt', tr: 'Ok Avı' } },
  biggest_number: { category: 'logic', family: 'math', mechanic: 'compare_numbers', min_difficulty: 2, name: { en: 'Biggest Number', tr: 'En Büyük Sayı' } },
  catch_falling: { category: 'reflex', family: 'reflex', mechanic: 'catch_moving', min_difficulty: 2, name: { en: 'Catch the Falling', tr: 'Düşeni Yakala' } },
  color_choice: { category: 'color', family: 'attention', mechanic: 'pick_attribute', min_difficulty: 1, name: { en: 'Color Choice', tr: 'Renk Seçimi' } },
  color_conflict: { category: 'attention', family: 'attention', mechanic: 'word_color_conflict', min_difficulty: 4, name: { en: 'Color Conflict', tr: 'Renk Çatışması' } },
  color_memory: { category: 'memory', family: 'memory', mechanic: 'recall_one', min_difficulty: 3, name: { en: 'Color Memory', tr: 'Renk Hafızası' } },
  count_flashes: { category: 'memory', family: 'memory', mechanic: 'count_events', min_difficulty: 3, name: { en: 'Count the Flashes', tr: 'Işıkları Say' } },
  count_objects: { category: 'attention', family: 'math', mechanic: 'count_objects', min_difficulty: 2, name: { en: 'Count the Objects', tr: 'Nesneleri Say' } },
  dodge_obstacle: { category: 'reflex', family: 'reflex', mechanic: 'avoid_obstacle', min_difficulty: 3, name: { en: 'Dodge the Obstacle', tr: 'Engelden Kaç' } },
  dont_tap: { category: 'attention', family: 'reflex', mechanic: 'hold_back', min_difficulty: 1, name: { en: "Don't Tap", tr: 'Dokunma' } },
  double_tap: { category: 'reflex', family: 'reflex', mechanic: 'repeat_tap', min_difficulty: 1, name: { en: 'Double Tap', tr: 'Çift Dokunuş' } },
  drag_to_target: { category: 'direction', family: 'coordination', mechanic: 'drag_to_place', min_difficulty: 2, name: { en: 'Drag to Target', tr: 'Hedefe Sürükle' } },
  escape_gap: { category: 'reflex', family: 'reflex', mechanic: 'avoid_obstacle', min_difficulty: 3, name: { en: 'Escape the Gap', tr: 'Boşluktan Kaç' } },
  even_odd: { category: 'logic', family: 'math', mechanic: 'parity', min_difficulty: 2, name: { en: 'Even or Odd', tr: 'Tek mi Çift mi' } },
  find_pair: { category: 'memory', family: 'memory', mechanic: 'find_same', min_difficulty: 3, name: { en: 'Find the Pair', tr: 'Eşini Bul' } },
  flash_target: { category: 'attention', family: 'reflex', mechanic: 'wait_for_signal', min_difficulty: 2, name: { en: 'Flash Target', tr: 'Parlayan Hedef' } },
  follow_the_eyes: { category: 'direction', family: 'spatial', mechanic: 'read_direction', min_difficulty: 2, name: { en: 'Follow the Eyes', tr: 'Gözleri Takip Et' } },
  gravity_switch: { category: 'direction', family: 'coordination', mechanic: 'steer_object', min_difficulty: 4, name: { en: 'Gravity Switch', tr: 'Yerçekimi Değişimi' } },
  hold_release: { category: 'reflex', family: 'reflex', mechanic: 'hold_and_release', min_difficulty: 3, name: { en: 'Hold and Release', tr: 'Basılı Tut ve Bırak' } },
  largest_shape: { category: 'shape', family: 'attention', mechanic: 'compare_size', min_difficulty: 1, name: { en: 'Largest Shape', tr: 'En Büyük Şekil' } },
  mirror_match: { category: 'logic', family: 'spatial', mechanic: 'mental_rotation', min_difficulty: 3, name: { en: 'Mirror Match', tr: 'Ayna Eşleşmesi' } },
  missing_number: { category: 'logic', family: 'math', mechanic: 'number_sequence', min_difficulty: 3, name: { en: 'Missing Number', tr: 'Eksik Sayı' } },
  missing_piece: { category: 'logic', family: 'spatial', mechanic: 'complete_shape', min_difficulty: 3, name: { en: 'Missing Piece', tr: 'Eksik Parça' } },
  moving_target: { category: 'reflex', family: 'reflex', mechanic: 'catch_moving', min_difficulty: 3, name: { en: 'Moving Target', tr: 'Hareketli Hedef' } },
  multi_touch: { category: 'reflex', family: 'coordination', mechanic: 'two_finger_touch', min_difficulty: 3, name: { en: 'Multi Touch', tr: 'Çoklu Dokunuş' } },
  number_memory: { category: 'memory', family: 'memory', mechanic: 'recall_one', min_difficulty: 3, name: { en: 'Number Memory', tr: 'Sayı Hafızası' } },
  odd_shape: { category: 'shape', family: 'attention', mechanic: 'odd_one_out', min_difficulty: 1, name: { en: 'Odd Shape Out', tr: 'Farklı Şekil' } },
  opposite_color_side: { category: 'color', family: 'attention', mechanic: 'sort_by_swipe', min_difficulty: 3, name: { en: 'Opposite Color Side', tr: 'Zıt Renk Tarafı' } },
  perfect_timing: { category: 'reflex', family: 'reflex', mechanic: 'stop_in_zone', min_difficulty: 3, name: { en: 'Perfect Timing', tr: 'Kusursuz Zamanlama' } },
  quick_math: { category: 'logic', family: 'math', mechanic: 'calculate', min_difficulty: 3, name: { en: 'Quick Math', tr: 'Hızlı Matematik' } },
  reverse_swipe: { category: 'direction', family: 'reflex', mechanic: 'swipe_opposite', min_difficulty: 4, name: { en: 'Reverse Swipe', tr: 'Ters Kaydırma' } },
  rule_switch: { category: 'attention', family: 'logic', mechanic: 'switch_rule', min_difficulty: 5, name: { en: 'Rule Switch', tr: 'Kural Değişimi' } },
  sequence_tap: { category: 'memory', family: 'coordination', mechanic: 'ordered_tap', min_difficulty: 3, name: { en: 'Sequence Tap', tr: 'Sıralı Dokunuş' } },
  shadow_match: { category: 'shape', family: 'attention', mechanic: 'match_outline', min_difficulty: 2, name: { en: 'Shadow Match', tr: 'Gölge Eşleşmesi' } },
  smallest_shape: { category: 'shape', family: 'attention', mechanic: 'compare_size', min_difficulty: 1, name: { en: 'Smallest Shape', tr: 'En Küçük Şekil' } },
  sort_left_right: { category: 'attention', family: 'attention', mechanic: 'sort_by_swipe', min_difficulty: 3, name: { en: 'Sort Left or Right', tr: 'Sağa Sola Ayır' } },
  stop_the_bar: { category: 'reflex', family: 'reflex', mechanic: 'stop_in_zone', min_difficulty: 3, name: { en: 'Stop the Bar', tr: 'Çubuğu Durdur' } },
  swipe_direction: { category: 'direction', family: 'reflex', mechanic: 'swipe_shown', min_difficulty: 1, name: { en: 'Swipe Direction', tr: 'Kaydırma Yönü' } },
  tap_target: { category: 'reaction', family: 'reflex', mechanic: 'single_tap', min_difficulty: 1, name: { en: 'Tap the Target', tr: 'Hedefe Dokun' } },
  true_false: { category: 'logic', family: 'math', mechanic: 'judge_statement', min_difficulty: 3, name: { en: 'True or False', tr: 'Doğru mu Yanlış mı' } },
  which_changed: { category: 'memory', family: 'memory', mechanic: 'detect_change', min_difficulty: 3, name: { en: 'What Changed?', tr: 'Ne Değişti?' } },
  word_color_match: { category: 'attention', family: 'attention', mechanic: 'word_color_conflict', min_difficulty: 3, name: { en: 'Word Color Match', tr: 'Kelime Renk Eşleşmesi' } },
  color_conflict_pro: { category: 'attention', family: 'attention', mechanic: 'word_color_conflict', min_difficulty: 4, name: { en: 'Colour Conflict Pro', tr: 'Renk Çatışması Pro' } },
  double_rule: { category: 'attention', family: 'logic', mechanic: 'match_conditions', min_difficulty: 3, name: { en: 'Double Rule', tr: 'Çift Kural' } },
  dual_focus: { category: 'attention', family: 'coordination', mechanic: 'watch_two', min_difficulty: 5, name: { en: 'Dual Focus', tr: 'Çift Odak' } },
  fake_target: { category: 'attention', family: 'attention', mechanic: 'moving_decoy', min_difficulty: 4, name: { en: 'Fake Target', tr: 'Sahte Hedef' } },
  logic_grid: { category: 'logic', family: 'logic', mechanic: 'match_conditions', min_difficulty: 5, name: { en: 'Logic Grid', tr: 'Mantık Izgarası' } },
  math_chain: { category: 'logic', family: 'math', mechanic: 'calculate', min_difficulty: 4, name: { en: 'Math Chain', tr: 'İşlem Zinciri' } },
  memory_grid: { category: 'memory', family: 'memory', mechanic: 'recall_cells', min_difficulty: 3, name: { en: 'Memory Grid', tr: 'Hafıza Izgarası' } },
  missing_pattern: { category: 'shape', family: 'logic', mechanic: 'continue_pattern', min_difficulty: 3, name: { en: 'Missing Pattern', tr: 'Eksik Desen' } },
  number_hunt: { category: 'attention', family: 'attention', mechanic: 'ordered_tap', min_difficulty: 3, name: { en: 'Number Hunt', tr: 'Sayı Avı' } },
  path_memory: { category: 'memory', family: 'memory', mechanic: 'recall_order', min_difficulty: 4, name: { en: 'Path Memory', tr: 'Yol Hafızası' } },
  precision_stop: { category: 'reflex', family: 'reflex', mechanic: 'stop_in_zone', min_difficulty: 5, name: { en: 'Precision Stop', tr: 'Hassas Durdurma' } },
  reverse_memory: { category: 'memory', family: 'memory', mechanic: 'recall_order', min_difficulty: 4, name: { en: 'Reverse Memory', tr: 'Ters Hafıza' } },
  rotating_shapes: { category: 'shape', family: 'spatial', mechanic: 'mental_rotation', min_difficulty: 4, name: { en: 'Rotating Shapes', tr: 'Dönen Şekiller' } },
  symbol_decoder: { category: 'logic', family: 'logic', mechanic: 'decode_symbols', min_difficulty: 4, name: { en: 'Symbol Decoder', tr: 'Sembol Çözücü' } },
  target_sequence: { category: 'reflex', family: 'coordination', mechanic: 'ordered_tap', min_difficulty: 5, name: { en: 'Target Sequence', tr: 'Hedef Sırası' } },
  visual_trap: { category: 'attention', family: 'attention', mechanic: 'compare_size', min_difficulty: 3, name: { en: 'Visual Trap', tr: 'Görsel Tuzak' } },
  more_dots: { category: 'attention', family: 'attention', mechanic: 'compare_quantity', min_difficulty: 1, name: { en: 'More Dots', tr: 'Hangisi Çok?' } },
  spot_difference: { category: 'attention', family: 'attention', mechanic: 'compare_scenes', min_difficulty: 1, name: { en: 'Spot the Difference', tr: 'Farkı Bul' } },
  hidden_objects: { category: 'attention', family: 'attention', mechanic: 'multi_search', min_difficulty: 2, name: { en: 'Hidden Objects', tr: 'Gizli Nesneler' } },
  tangled_lines: { category: 'attention', family: 'attention', mechanic: 'trace_line', min_difficulty: 2, name: { en: 'Tangled Lines', tr: 'Karışık Çizgiler' } },
  multi_tracker: { category: 'attention', family: 'attention', mechanic: 'track_objects', min_difficulty: 4, name: { en: 'Multi Tracker', tr: 'Çoklu Takip' } },
  pop_all: { category: 'reflex', family: 'reflex', mechanic: 'clear_targets', min_difficulty: 1, name: { en: 'Pop Them All', tr: 'Hepsini Patlat' } },
  alternating_targets: { category: 'reflex', family: 'coordination', mechanic: 'alternate_tap', min_difficulty: 1, name: { en: 'Alternating Targets', tr: 'Sağ Sol' } },
  rhythm_tap: { category: 'reflex', family: 'coordination', mechanic: 'keep_rhythm', min_difficulty: 3, name: { en: 'Follow the Rhythm', tr: 'Ritmi Yakala' } },
  swipe_combo: { category: 'direction', family: 'coordination', mechanic: 'swipe_chain', min_difficulty: 1, name: { en: 'Swipe Combo', tr: 'Kaydırma Kombosu' } },
  trace_path: { category: 'direction', family: 'coordination', mechanic: 'trace_path', min_difficulty: 1, name: { en: 'Moving Path', tr: 'Yolu Çiz' } },
  dice_total: { category: 'logic', family: 'math', mechanic: 'add_visually', min_difficulty: 1, name: { en: 'Dice Total', tr: 'Zar Toplamı' } },
  closest_number: { category: 'logic', family: 'math', mechanic: 'estimate', min_difficulty: 1, name: { en: 'Closest Number', tr: 'En Yakın Sayı' } },
  make_sum: { category: 'logic', family: 'math', mechanic: 'find_pair_sum', min_difficulty: 2, name: { en: 'Make the Sum', tr: 'Toplamı Bul' } },
  balance_scale: { category: 'logic', family: 'logic', mechanic: 'order_by_weight', min_difficulty: 1, name: { en: 'Balance Scale', tr: 'Terazi' } },
  gear_train: { category: 'logic', family: 'logic', mechanic: 'follow_chain', min_difficulty: 2, name: { en: 'Gear Train', tr: 'Dişliler' } },
  turn_compass: { category: 'direction', family: 'spatial', mechanic: 'rotate_heading', min_difficulty: 2, name: { en: 'Direction Challenge', tr: 'Yön Bul' } },
  map_route: { category: 'direction', family: 'spatial', mechanic: 'follow_route', min_difficulty: 1, name: { en: 'Map Route', tr: 'Rota' } },
  block_count: { category: 'shape', family: 'spatial', mechanic: 'count_volume', min_difficulty: 2, name: { en: 'Count the Blocks', tr: 'Küpleri Say' } },
  missing_object: { category: 'memory', family: 'memory', mechanic: 'recall_absent', min_difficulty: 1, name: { en: 'What Is Missing?', tr: 'Ne Eksik?' } },
  linked_memory: { category: 'memory', family: 'memory', mechanic: 'recall_pairs', min_difficulty: 2, name: { en: 'Linked Memory', tr: 'Eşli Hafıza' } },
  missing_letter: { category: 'attention', family: 'language', mechanic: 'complete_word', min_difficulty: 1, name: { en: 'Missing Letter', tr: 'Eksik Harf' } },
  real_word: { category: 'attention', family: 'language', mechanic: 'recognize_word', min_difficulty: 1, name: { en: 'Fast Vocabulary', tr: 'Doğru Kelime' } },
  odd_word: { category: 'logic', family: 'language', mechanic: 'group_words', min_difficulty: 1, name: { en: 'Odd Word Out', tr: 'Farklı Kelime' } },
  word_opposites: { category: 'logic', family: 'language', mechanic: 'opposite_word', min_difficulty: 2, name: { en: 'Word Opposites', tr: 'Zıt Anlam' } },
  word_scramble: { category: 'logic', family: 'language', mechanic: 'spell_word', min_difficulty: 3, name: { en: 'Word Scramble', tr: 'Harf Karmaşası' } },
};
/**
 * Casual modes only. Ranked, duels, official daily challenges and AI Battle use the signed RANKED_CATALOG and
 * deterministic seeds; live config never reaches them, so active competitive runs are unaffected by a publish.
 */
export const CASUAL_MODES = ['classic', 'survival', 'zen', 'focus', 'marathon', 'practice'] as const;
export const ROUND_DURATIONS_MS = [1000, 2000, 3000, 4000, 5000] as const;
export const MIN_PLAYABLE_PER_MODE = 4;

/** Floors from the shipped ad_config.tres: remote policy may only be stricter. */
export const AD_FLOORS = {
  interstitial_min_completed_runs: 3,
  interstitial_every_n_completed_runs: 3,
  interstitial_min_interval_seconds: 120,
  first_session_grace_runs: 2,
  interstitial_max_per_session: 4,
  interstitial_max_per_day: 12,
  rewarded_max_per_day: 8,
  rewarded_cooldown_seconds: 60,
} as const;
/** Placements reviewed in OS-39. Nothing else (e.g. mid-round, ranked, duel) can be enabled remotely. */
export const SAFE_PLACEMENTS = ['menu_banner', 'result_interstitial', 'result_continue', 'result_double_score', 'shop_bonus', 'daily_bonus'] as const;

/** Flags that may never be switched at runtime. */
export const DEPLOY_ONLY_FLAGS: readonly Feature[] = ['FEATURE_ONLINE_AUTH', 'FEATURE_ADMIN_API', 'FEATURE_AI_RANKED_MATCHES'];
export const RUNTIME_FLAGS: readonly Feature[] = FEATURES.filter((flag) => !DEPLOY_ONLY_FLAGS.includes(flag));
/** dependent → requirement. Disabling a requirement while its dependent stays on is refused. */
export const FLAG_DEPENDENCIES: Partial<Record<Feature, Feature>> = {
  FEATURE_COSMETIC_SHOP: 'FEATURE_SOFT_CURRENCY',
  FEATURE_COSMETIC_BUNDLES: 'FEATURE_COSMETIC_SHOP',
  FEATURE_ADMOB_SSV: 'FEATURE_SOFT_CURRENCY',
  FEATURE_REWARDED_CONTINUE: 'FEATURE_REWARDED_ADS',
  FEATURE_REWARDED_DOUBLE_SCORE: 'FEATURE_REWARDED_ADS',
  FEATURE_SEASONS: 'FEATURE_RANKED_PLAY',
  FEATURE_BOT_LEADERBOARDS: 'FEATURE_BOT_PLAYERS',
  FEATURE_BOT_DYNAMIC_SCORES: 'FEATURE_BOT_PLAYERS',
  FEATURE_AI_MATCHMAKING_FALLBACK: 'FEATURE_QUICK_MATCH',
  FEATURE_NOTIFICATION_CAMPAIGNS: 'FEATURE_PUSH_NOTIFICATIONS',
  FEATURE_NOTIFICATION_RETENTION: 'FEATURE_PUSH_NOTIFICATIONS',
};

export const DEFAULTS: Record<LiveDomain, Record<string, unknown>> = {
  minigames: { games: {} },
  ads: {},
  flags: { disabled: [] }, bots: {}, ai: {},
  notifications: {}, templates: { overrides: {} }, economy: {},
};

/** Catalog types the worker sends on its own (not campaign or support free text): the automations admins may pause. */
export const AUTOMATED_TYPES = Object.keys(CATALOG).filter((type) => !FREE_TEXT_TYPES.includes(type));
/** Frequency caps may only tighten the NOTIFICATION_* deployment values; these bounds only reject nonsense. */
export const NOTIFICATION_LIMITS = { max_daily_reminders: [0, 10], max_weekly_engagement: [0, 50], min_interval_hours: [1, 168] } as const;
export const TEMPLATE_MAX_LENGTH = 160;
/** Ads kill switch: everything a client may show is off. SSV stays on so ads already watched still pay out. */
export const ADS_KILLED = {
  banner_enabled: false, interstitial_enabled: false, rewarded_continue: false, rewarded_double_score: false,
  shop_bonus: false, daily_bonus: false, placements: [], kill_switch: true,
} as const;

type Errors = string[];
const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const isInt = (value: unknown, min: number, max: number) => Number.isInteger(value) && (value as number) >= min && (value as number) <= max;
const KEY_NAME = /^[A-Z0-9_]{3,64}$/;

export function validate(domain: LiveDomain, payload: unknown, env: { enabled: (flag: Feature) => boolean } = { enabled: () => true }): Errors {
  if (!isObject(payload)) return ['PAYLOAD_NOT_OBJECT'];
  if (JSON.stringify(payload).length > 64_000) return ['PAYLOAD_TOO_LARGE'];
  if (domain === 'minigames') return validateMinigames(payload);
  if (domain === 'ads') return validateAds(payload);
  if (domain === 'bots' || domain === 'ai') return validateCompetitionPolicy(domain, payload);
  if (domain === 'notifications') return validateNotifications(payload);
  if (domain === 'templates') return validateTemplates(payload);
  if (domain === 'economy') return validateEconomy(payload);
  return validateFlags(payload, env);
}

function unknownKeys(value: Record<string, unknown>, allowed: readonly string[], prefix: string, errors: Errors) {
  for (const key of Object.keys(value)) if (!allowed.includes(key)) errors.push(`${prefix}UNKNOWN_FIELD:${key}`);
}

function validateMinigames(payload: Record<string, unknown>): Errors {
  const errors: Errors = [];
  unknownKeys(payload, ['games'], '', errors);
  const games = payload.games;
  if (!isObject(games)) return [...errors, 'GAMES_NOT_OBJECT'];
  for (const [id, raw] of Object.entries(games)) {
    if (!(MINIGAME_IDS as readonly string[]).includes(id)) { errors.push(`UNKNOWN_MINIGAME:${id}`); continue; }
    if (!isObject(raw)) { errors.push(`GAME_NOT_OBJECT:${id}`); continue; }
    unknownKeys(raw, ['enabled', 'weight', 'modes', 'min_difficulty', 'max_difficulty', 'round_durations_ms', 'tutorial_key', 'guide_key', 'min_client_version'], `${id}:`, errors);
    if (raw.enabled !== undefined && typeof raw.enabled !== 'boolean') errors.push(`${id}:ENABLED_NOT_BOOLEAN`);
    if (raw.weight !== undefined && !isInt(raw.weight, 0, 100)) errors.push(`${id}:WEIGHT_RANGE`);
    if (raw.modes !== undefined && (!Array.isArray(raw.modes) || !raw.modes.every((m) => (CASUAL_MODES as readonly unknown[]).includes(m)))) {
      errors.push(`${id}:MODES_INVALID`);
    }
    const min = raw.min_difficulty ?? 1;
    const max = raw.max_difficulty ?? 10;
    if (!isInt(min, 1, 10) || !isInt(max, 1, 10) || (min as number) > (max as number)) errors.push(`${id}:DIFFICULTY_RANGE`);
    if (raw.round_durations_ms !== undefined && (!Array.isArray(raw.round_durations_ms) || !raw.round_durations_ms.length
      || !raw.round_durations_ms.every((d) => (ROUND_DURATIONS_MS as readonly unknown[]).includes(d)))) {
      errors.push(`${id}:DURATIONS_INVALID`);
    } else if (Array.isArray(raw.round_durations_ms)
      && raw.round_durations_ms.some((d) => Number(d) < minDuration(id as typeof MINIGAME_IDS[number]))) {
      errors.push(`${id}:DURATION_BELOW_MINIMUM`);
    }
    for (const key of ['tutorial_key', 'guide_key'] as const) {
      if (raw[key] !== undefined && (typeof raw[key] !== 'string' || !KEY_NAME.test(raw[key] as string))) errors.push(`${id}:${key.toUpperCase()}_INVALID`);
    }
    if (raw.min_client_version !== undefined && !isVersion(raw.min_client_version)) errors.push(`${id}:MIN_CLIENT_VERSION_INVALID`);
  }
  for (const mode of CASUAL_MODES) {
    const playable = MINIGAME_IDS.filter((id) => {
      const entry = isObject(games[id]) ? games[id] as Record<string, unknown> : {};
      const modes = Array.isArray(entry.modes) ? entry.modes : CASUAL_MODES;
      return entry.enabled !== false && entry.weight !== 0 && modes.includes(mode);
    });
    if (playable.length < MIN_PLAYABLE_PER_MODE) errors.push(`EMPTY_CATALOG:${mode}`);
  }
  return errors;
}

function validateAds(payload: Record<string, unknown>): Errors {
  const errors: Errors = [];
  const bools = ['banner_enabled', 'interstitial_enabled', 'rewarded_continue', 'rewarded_double_score', 'shop_bonus', 'daily_bonus', 'kill_switch'];
  unknownKeys(payload, [...bools, ...Object.keys(AD_FLOORS), 'rewarded_daily_limits', 'rewarded_amounts', 'placements'], '', errors);
  const amounts = payload.rewarded_amounts;
  if (amounts !== undefined) {
    if (!isObject(amounts)) errors.push('REWARDED_AMOUNTS_NOT_OBJECT');
    else for (const [type, value] of Object.entries(amounts)) {
      const rule = AD_REWARD_RULES[type];
      // Server payouts may be lowered, never raised above the reviewed amount.
      if (!rule) errors.push(`UNKNOWN_REWARD_TYPE:${type}`);
      else if (!isInt(value, 1, rule.amount)) errors.push(`${type.toUpperCase()}_AMOUNT_ABOVE_SERVER_CAP`);
    }
  }
  for (const key of bools) if (payload[key] !== undefined && typeof payload[key] !== 'boolean') errors.push(`${key.toUpperCase()}_NOT_BOOLEAN`);
  for (const [key, floor] of Object.entries(AD_FLOORS)) {
    const value = payload[key];
    if (value === undefined) continue;
    // "min/every/grace/interval/cooldown" may only grow; "max" caps may only shrink.
    const stricter = key.includes('_max_') ? isInt(value, 0, floor) : isInt(value, floor, 100_000);
    if (!stricter) errors.push(`${key.toUpperCase()}_LOOSER_THAN_SAFETY_FLOOR`);
  }
  const limits = payload.rewarded_daily_limits;
  if (limits !== undefined) {
    if (!isObject(limits)) errors.push('REWARDED_DAILY_LIMITS_NOT_OBJECT');
    else for (const [type, value] of Object.entries(limits)) {
      const rule = AD_REWARD_RULES[type];
      if (!rule) errors.push(`UNKNOWN_REWARD_TYPE:${type}`);
      else if (!isInt(value, 0, Math.min(rule.perDay, CURRENCY_REWARDS_PER_DAY))) errors.push(`${type.toUpperCase()}_LIMIT_ABOVE_SERVER_CAP`);
    }
  }
  if (payload.placements !== undefined && (!Array.isArray(payload.placements)
    || !payload.placements.every((p) => (SAFE_PLACEMENTS as readonly unknown[]).includes(p)))) {
    errors.push('UNSAFE_PLACEMENT');
  }
  return errors;
}

function validateNotifications(payload: Record<string, unknown>): Errors {
  const errors: Errors = [];
  unknownKeys(payload, [...Object.keys(NOTIFICATION_LIMITS), 'automations'], '', errors);
  for (const [key, [min, max]] of Object.entries(NOTIFICATION_LIMITS)) {
    if (payload[key] !== undefined && !isInt(payload[key], min, max)) errors.push(`${key.toUpperCase()}_RANGE`);
  }
  const automations = payload.automations;
  if (automations !== undefined) {
    if (!isObject(automations)) errors.push('AUTOMATIONS_NOT_OBJECT');
    else for (const [type, value] of Object.entries(automations)) {
      if (!AUTOMATED_TYPES.includes(type)) errors.push(`UNKNOWN_AUTOMATION:${type}`);
      else if (typeof value !== 'boolean') errors.push(`${type}:NOT_BOOLEAN`);
    }
  }
  return errors;
}

const placeholders = (text = '') => new Set(Array.from(text.matchAll(/\{(\w+)\}/g), (match) => match[1]));

function validateTemplates(payload: Record<string, unknown>): Errors {
  const errors: Errors = [];
  unknownKeys(payload, ['overrides'], '', errors);
  const overrides = payload.overrides;
  if (!isObject(overrides)) return [...errors, 'OVERRIDES_NOT_OBJECT'];
  for (const [type, raw] of Object.entries(overrides)) {
    if (!AUTOMATED_TYPES.includes(type)) { errors.push(`UNKNOWN_TEMPLATE:${type}`); continue; }
    if (!isObject(raw)) { errors.push(`${type}:NOT_OBJECT`); continue; }
    unknownKeys(raw, ['en', 'tr'], `${type}:`, errors);
    const text = CATALOG[type as keyof typeof CATALOG].text as Record<string, string>;
    const allowed = new Set([...placeholders(text.en), ...placeholders(text.tr)]);
    for (const locale of ['en', 'tr']) {
      const value = raw[locale];
      if (typeof value !== 'string' || !value.trim()) { errors.push(`${type}:${locale.toUpperCase()}_REQUIRED`); continue; }
      if (value.length > TEMPLATE_MAX_LENGTH) errors.push(`${type}:${locale.toUpperCase()}_TOO_LONG`);
      if (/https?:|www\.|:\/\/|[<>]|[\u0000-\u001f]/i.test(value)) errors.push(`${type}:${locale.toUpperCase()}_UNSAFE_TEXT`);
      for (const name of placeholders(value)) if (!allowed.has(name)) errors.push(`${type}:${locale.toUpperCase()}_UNKNOWN_VARIABLE:${name}`);
    }
  }
  return errors;
}

function validateFlags(payload: Record<string, unknown>, env: { enabled: (flag: Feature) => boolean }): Errors {
  const errors: Errors = [];
  unknownKeys(payload, ['disabled'], '', errors);
  const disabled = payload.disabled;
  if (!Array.isArray(disabled)) return [...errors, 'DISABLED_NOT_ARRAY'];
  for (const flag of disabled) {
    if (!(RUNTIME_FLAGS as readonly unknown[]).includes(flag)) errors.push(`FLAG_NOT_RUNTIME_SAFE:${String(flag)}`);
  }
  const off = new Set(disabled as Feature[]);
  for (const [dependent, requirement] of Object.entries(FLAG_DEPENDENCIES) as [Feature, Feature][]) {
    if (off.has(requirement) && !off.has(dependent) && env.enabled(dependent)) {
      errors.push(`FLAG_DEPENDENCY:${dependent}_REQUIRES_${requirement}`);
    }
  }
  return errors;
}

export function isVersion(value: unknown): value is string {
  return typeof value === 'string' && /^\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(value);
}

/** Flags that must also go off when `flag` is switched off (transitive). */
export function withDependents(flags: Iterable<Feature>): Feature[] {
  const out = new Set(flags);
  let grew = true;
  while (grew) {
    grew = false;
    for (const [dependent, requirement] of Object.entries(FLAG_DEPENDENCIES) as [Feature, Feature][]) {
      if (out.has(requirement) && !out.has(dependent)) { out.add(dependent); grew = true; }
    }
  }
  return [...out];
}

/** Shallow per-key diff for change previews. */
export function diff(before: Record<string, unknown>, after: Record<string, unknown>) {
  const keys = new Set([...Object.keys(before), ...Object.keys(after)]);
  const changes: { key: string; before: unknown; after: unknown }[] = [];
  for (const key of keys) {
    if (JSON.stringify(before[key]) !== JSON.stringify(after[key])) changes.push({ key, before: before[key] ?? null, after: after[key] ?? null });
  }
  return changes;
}

/**
 * Every registered game with its defaults merged with a published minigames payload, as the client applies it
 * between runs: overrides narrow the registry, they never widen it (the bundled min difficulty still applies).
 */
function minDuration(id: typeof MINIGAME_IDS[number]): number {
  return MINIGAME_MIN_DURATION_MS[id] ?? 1000;
}

export function effectiveCatalog(payload: unknown) {
  const games = isObject(payload) && isObject(payload.games) ? payload.games : {};
  return MINIGAME_IDS.map((id) => {
    const base = MINIGAME_CATALOG[id];
    const entry = isObject(games[id]) ? games[id] as Record<string, unknown> : {};
    const min = Math.max(base.min_difficulty, Number(entry.min_difficulty ?? 1));
    return {
      id, name: base.name, category: base.category, family: base.family, mechanic: base.mechanic, default_min_difficulty: base.min_difficulty,
      enabled: entry.enabled !== false && entry.weight !== 0,
      weight: typeof entry.weight === 'number' ? entry.weight : 100,
      modes: Array.isArray(entry.modes) ? entry.modes : [...CASUAL_MODES],
      min_difficulty: min, max_difficulty: Number(entry.max_difficulty ?? 10),
      round_durations_ms: Array.isArray(entry.round_durations_ms) ? entry.round_durations_ms
        : ROUND_DURATIONS_MS.filter((ms) => ms >= minDuration(id)),
      min_client_version: typeof entry.min_client_version === 'string' ? entry.min_client_version : null,
      overridden: Object.keys(entry).length > 0,
      // OS45 read-only metadata from the bundled game; competitive play stays on its own server catalog.
      min_duration_ms: minDuration(id), recommended_duration_ms: Math.max(3000, minDuration(id)),
      supported_difficulties: ['easy', 'normal', 'hard', 'expert'], competitive: false,
      catalog_version: MINIGAME_CATALOG_VERSION,
    };
  });
}

/** Admin-managed SC rewards. Unset fields keep the code defaults; values are bounded so a typo cannot flood the economy. */
export const ECONOMY_REWARD_MAX_SC = 10_000;
const ECONOMY_REWARD_FIELDS = ['daily_completion_sc', 'duel_completion_sc', 'duel_victory_bonus_sc', 'duel_draw_bonus_sc'] as const;
export type EconomyPolicy = {
  daily_completion_sc: number;
  streak_milestones: { streak: number; sc: number; claim_id: string }[];
  duel: { completionSc: number; victoryBonusSc: number; drawBonusSc: number; dailyRewardedDuels: number };
  admin_limits: { large_grant_sc: number; max_grant_sc: number };
};

function validateEconomy(payload: Record<string, unknown>): Errors {
  const errors: Errors = [];
  unknownKeys(payload, [...ECONOMY_REWARD_FIELDS, 'duel_daily_rewarded', 'streak_milestones', 'admin_large_grant_sc', 'admin_max_grant_sc'], '', errors);
  for (const key of ECONOMY_REWARD_FIELDS) {
    if (payload[key] !== undefined && !isInt(payload[key], 0, ECONOMY_REWARD_MAX_SC)) errors.push(`${key.toUpperCase()}_RANGE`);
  }
  if (payload.duel_daily_rewarded !== undefined && !isInt(payload.duel_daily_rewarded, 0, 50)) errors.push('DUEL_DAILY_REWARDED_RANGE');
  const milestones = payload.streak_milestones;
  if (milestones !== undefined) {
    if (!isObject(milestones)) errors.push('STREAK_MILESTONES_NOT_OBJECT');
    // Claim ids are keyed by streak, so only the existing streaks can be repriced.
    else for (const [streak, sc] of Object.entries(milestones)) {
      if (!DAILY_STREAK_MILESTONES.some((entry) => String(entry.streak) === streak)) errors.push(`UNKNOWN_STREAK_MILESTONE:${streak}`);
      else if (!isInt(sc, 0, ECONOMY_REWARD_MAX_SC)) errors.push(`STREAK_${streak}_RANGE`);
    }
  }
  // The deployment env values stay the hard ceiling; the admin value may only tighten them.
  for (const key of ['admin_large_grant_sc', 'admin_max_grant_sc']) {
    if (payload[key] !== undefined && !isInt(payload[key], 1, 10_000_000)) errors.push(`${key.toUpperCase()}_RANGE`);
  }
  if (Number.isInteger(payload.admin_large_grant_sc) && Number.isInteger(payload.admin_max_grant_sc)
    && (payload.admin_large_grant_sc as number) > (payload.admin_max_grant_sc as number)) errors.push('LARGE_GRANT_ABOVE_MAX_GRANT');
  return errors;
}

export function economyPolicy(payload: Record<string, unknown>, env: { adminLargeGrantSc: number; adminMaxGrantSc: number }): EconomyPolicy {
  const pick = (key: string, fallback: number) => (Number.isInteger(payload[key]) ? payload[key] as number : fallback);
  const milestones = isObject(payload.streak_milestones) ? payload.streak_milestones : {};
  const maxGrant = Math.min(pick('admin_max_grant_sc', env.adminMaxGrantSc), env.adminMaxGrantSc);
  return {
    daily_completion_sc: pick('daily_completion_sc', DAILY_COMPLETION_SC),
    streak_milestones: DAILY_STREAK_MILESTONES.map((entry) => ({
      ...entry, sc: Number.isInteger(milestones[String(entry.streak)]) ? milestones[String(entry.streak)] as number : entry.sc,
    })),
    duel: {
      completionSc: pick('duel_completion_sc', DUEL_REWARDS.completionSc),
      victoryBonusSc: pick('duel_victory_bonus_sc', DUEL_REWARDS.victoryBonusSc),
      drawBonusSc: pick('duel_draw_bonus_sc', DUEL_REWARDS.drawBonusSc),
      dailyRewardedDuels: pick('duel_daily_rewarded', DUEL_REWARDS.dailyRewardedDuels),
    },
    admin_limits: {
      large_grant_sc: Math.min(pick('admin_large_grant_sc', env.adminLargeGrantSc), env.adminLargeGrantSc, maxGrant),
      max_grant_sc: maxGrant,
    },
  };
}
