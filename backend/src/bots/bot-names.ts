/** Deterministic pool of 100 unique bot display names. */
export const BOT_USERNAMES: readonly string[] = [
  'BlockTitan', 'PuzzleLegend', 'NeonMaster', 'CubeHunter', 'PixelStorm',
  'ShadowBlocks', 'GridMaster', 'TurboCube', 'BlockWizard', 'NovaPuzzle',
  'ArcaneGrid', 'BlinkSquare', 'BoltCascade', 'BrightHex', 'ChronoTap',
  'CircuitPulse', 'ClearLane', 'CobaltNest', 'CometStack', 'CoreReflex',
  'CrystalTap', 'CyberBrick', 'DashPrism', 'DeltaForge', 'EchoLattice',
  'EmberTile', 'FluxArena', 'FrostGlyph', 'GalaxyTap', 'GhostFrame',
  'GlintVector', 'GravityTap', 'HaloBrick', 'HelixPulse', 'HyperLattice',
  'IonCascade', 'IronPuzzle', 'JadeCircuit', 'KarmaStack', 'KineticOrb',
  'LaserNest', 'LumenGrid', 'LunarBrick', 'MagnetTap', 'MatrixCube',
  'MirageTile', 'MonoPulse', 'NebulaTap', 'NexusBrick', 'NightVector',
  'NovaLatch', 'OmegaGrid', 'OrbitTap', 'OnyxCascade', 'PhotonNest',
  'PlasmaTile', 'PrismForge', 'PulseArena', 'QuantumTap', 'QuasarBrick',
  'QuickLattice', 'RadiantCube', 'RapidHex', 'RavenStack', 'ReflexNest',
  'RiftPuzzle', 'RocketTile', 'RubyCircuit', 'SageVector', 'SignalTap',
  'SilverGrid', 'SkyCascade', 'SolarBrick', 'SonicNest', 'SparkLattice',
  'SpectraTap', 'SpikeCube', 'StarForge', 'StaticPulse', 'StormTile',
  'SurgeArena', 'SwiftHex', 'SynthBrick', 'TempoTap', 'TetraNest',
  'ThunderGrid', 'TitanCascade', 'TorrentTap', 'UltraBrick', 'VectorPulse',
  'VelvetCube', 'VortexTile', 'WarpArena', 'WaveHex', 'ZenithTap',
  'ZeroGravity', 'ZodiacBrick', 'ZoomLattice', 'AetherTap', 'BinaryNest',
] as const;

export const BOT_REGIONS: readonly string[] = [
  'US', 'TR', 'DE', 'GB', 'FR', 'BR', 'JP', 'KR', 'IN', 'CA',
  'AU', 'NL', 'ES', 'IT', 'PL', 'MX', 'SE', 'NO', 'PT', 'AE',
] as const;

export const BOT_AVATARS: readonly string[] = [
  'avatar_default', 'avatar_neon', 'avatar_sunrise', 'avatar_cat', 'avatar_dog',
  'avatar_fox', 'avatar_owl', 'avatar_bear', 'avatar_lion', 'avatar_dragon',
  'avatar_ninja', 'avatar_knight', 'avatar_astronaut', 'avatar_alien', 'avatar_ghost',
  'avatar_frog', 'avatar_octopus', 'avatar_crystal', 'avatar_crown', 'avatar_lightning',
  'avatar_moon',
] as const;

export type BotSkill = 'BEGINNER' | 'AMATEUR' | 'INTERMEDIATE' | 'PROFESSIONAL' | 'ELITE';

export const BOT_SKILL_QUOTA: Readonly<Record<BotSkill, number>> = {
  BEGINNER: 25,
  AMATEUR: 30,
  INTERMEDIATE: 25,
  PROFESSIONAL: 15,
  ELITE: 5,
};

export const BOT_PLAY_STYLES = ['AGGRESSIVE', 'STEADY', 'BURSTY', 'CAUTIOUS'] as const;
export const BOT_ACTIVITY = ['LOW', 'MEDIUM', 'HIGH'] as const;
export const BOT_MODES = ['classic', 'survival', 'extreme'] as const;
