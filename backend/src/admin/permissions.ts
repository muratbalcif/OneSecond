/** OS-43A roles. The gateway asserts one role per request; the key's allowed roles cap it. */
export const ROLES = [
  'SUPER_ADMIN', 'GAME_ADMIN', 'PLAYER_SUPPORT', 'MODERATOR', 'ECONOMY_MANAGER', 'MARKETING_MANAGER', 'ANALYTICS_VIEWER',
] as const;
export type Role = typeof ROLES[number];

const ALL: readonly Role[] = ROLES;
const SUPPORT_SIDE: readonly Role[] = ['SUPER_ADMIN', 'GAME_ADMIN', 'PLAYER_SUPPORT', 'MODERATOR'];

/** Permission → roles. SUPER_ADMIN holds everything; it is listed explicitly so the matrix reads top to bottom. */
export const PERMISSIONS = {
  'dashboard.read': ALL,
  'players.read': [...SUPPORT_SIDE, 'ECONOMY_MANAGER'],
  'players.pii': ['SUPER_ADMIN', 'PLAYER_SUPPORT'],
  'players.suspend': ['SUPER_ADMIN', 'GAME_ADMIN', 'PLAYER_SUPPORT', 'MODERATOR'],
  'players.suspend.permanent': ['SUPER_ADMIN', 'MODERATOR'],
  'players.sessions.revoke': ['SUPER_ADMIN', 'PLAYER_SUPPORT', 'MODERATOR'],
  'players.notes': SUPPORT_SIDE,
  'players.deletion.review': ['SUPER_ADMIN', 'PLAYER_SUPPORT'],
  'economy.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'PLAYER_SUPPORT', 'ECONOMY_MANAGER', 'ANALYTICS_VIEWER'],
  'economy.grant': ['SUPER_ADMIN', 'PLAYER_SUPPORT', 'ECONOMY_MANAGER'],
  'economy.grant.large': ['SUPER_ADMIN', 'ECONOMY_MANAGER'],
  'economy.correct': ['SUPER_ADMIN', 'ECONOMY_MANAGER'],
  'economy.catalog.write': ['SUPER_ADMIN', 'ECONOMY_MANAGER'],
  'cosmetics.grant': ['SUPER_ADMIN', 'PLAYER_SUPPORT', 'ECONOMY_MANAGER'],
  'purchases.read': ['SUPER_ADMIN', 'PLAYER_SUPPORT', 'ECONOMY_MANAGER'],
  'seasons.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'PLAYER_SUPPORT', 'MODERATOR', 'ANALYTICS_VIEWER', 'ECONOMY_MANAGER'],
  'seasons.write': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'seasons.exceptional': ['SUPER_ADMIN'],
  'ranked.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'MODERATOR', 'PLAYER_SUPPORT', 'ANALYTICS_VIEWER'],
  'ranked.review': ['SUPER_ADMIN', 'GAME_ADMIN', 'MODERATOR'],
  'ranked.correct': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'challenges.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'ANALYTICS_VIEWER', 'PLAYER_SUPPORT'],
  'bots.write': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'challenges.write': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'challenges.rewards.retry': ['SUPER_ADMIN', 'ECONOMY_MANAGER'],
  'liveconfig.bots.write': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'liveconfig.ai.write': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'bots.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'ANALYTICS_VIEWER'],
  'liveconfig.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'ECONOMY_MANAGER', 'MARKETING_MANAGER', 'ANALYTICS_VIEWER'],
  'liveconfig.minigames.write': ['SUPER_ADMIN', 'GAME_ADMIN'],
  'liveconfig.ads.write': ['SUPER_ADMIN', 'GAME_ADMIN', 'MARKETING_MANAGER'],
  'liveconfig.flags.write': ['SUPER_ADMIN'],
  'liveconfig.notifications.write': ['SUPER_ADMIN', 'MARKETING_MANAGER'],
  'liveconfig.templates.write': ['SUPER_ADMIN', 'MARKETING_MANAGER'],
  'liveconfig.economy.write': ['SUPER_ADMIN', 'ECONOMY_MANAGER'],
  'ads.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'PLAYER_SUPPORT', 'ECONOMY_MANAGER', 'MARKETING_MANAGER'],
  'notifications.read': ['SUPER_ADMIN', 'MARKETING_MANAGER', 'PLAYER_SUPPORT', 'ANALYTICS_VIEWER'],
  'notifications.send': ['SUPER_ADMIN', 'PLAYER_SUPPORT', 'MARKETING_MANAGER'],
  'notifications.campaign': ['SUPER_ADMIN', 'MARKETING_MANAGER'],
  'moderation.read': ['SUPER_ADMIN', 'MODERATOR', 'PLAYER_SUPPORT'],
  'integrity.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'MODERATOR'],
  'moderation.warn': ['SUPER_ADMIN', 'MODERATOR'],
  'moderation.write': ['SUPER_ADMIN', 'MODERATOR'],
  'analytics.read': ['SUPER_ADMIN', 'GAME_ADMIN', 'ANALYTICS_VIEWER', 'MARKETING_MANAGER', 'ECONOMY_MANAGER'],
  'audit.read': ['SUPER_ADMIN'],
  'support.read': SUPPORT_SIDE,
  'support.reply': ['SUPER_ADMIN', 'PLAYER_SUPPORT', 'MODERATOR'],
  'support.manage': ['SUPER_ADMIN', 'PLAYER_SUPPORT'],
} as const satisfies Record<string, readonly Role[]>;
export type Permission = keyof typeof PERMISSIONS;

export function can(role: Role, permission: Permission): boolean {
  return (PERMISSIONS[permission] as readonly Role[]).includes(role);
}

export function permissionsOf(role: Role): Permission[] {
  return (Object.keys(PERMISSIONS) as Permission[]).filter((permission) => can(role, permission));
}
