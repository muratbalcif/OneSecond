import { Injectable } from '@nestjs/common';
import { RedisService } from '../common/redis.service';
import { FRIEND_LIMITS } from './social-limits';

export type PresenceStatus = 'ONLINE' | 'OFFLINE' | 'IN_GAME' | 'UNKNOWN';

@Injectable()
export class PresenceService {
  constructor(private readonly redis: RedisService) {}

  async heartbeat(playerId: string, status: 'ONLINE' | 'IN_GAME' = 'ONLINE'): Promise<{ status: string; ttl_sec: number }> {
    const key = this.key(playerId);
    try {
      await this.redis.client.set(key, status, { EX: FRIEND_LIMITS.presenceTtlSec });
      return { status, ttl_sec: FRIEND_LIMITS.presenceTtlSec };
    } catch {
      return { status: 'UNKNOWN', ttl_sec: 0 };
    }
  }

  async statusFor(playerId: string, allowReveal: boolean): Promise<PresenceStatus> {
    if (!allowReveal) return 'OFFLINE';
    try {
      const value = await this.redis.client.get(this.key(playerId));
      if (value === 'ONLINE' || value === 'IN_GAME') return value;
      return 'OFFLINE';
    } catch {
      return 'UNKNOWN';
    }
  }

  async statuses(ids: string[], reveal: Map<string, boolean>): Promise<Map<string, PresenceStatus>> {
    const result = new Map<string, PresenceStatus>();
    if (ids.length === 0) return result;
    try {
      const values = await this.redis.client.mGet(ids.map((id) => this.key(id)));
      ids.forEach((id, index) => {
        if (!reveal.get(id)) {
          result.set(id, 'OFFLINE');
          return;
        }
        const value = values[index];
        result.set(id, value === 'ONLINE' || value === 'IN_GAME' ? value : 'OFFLINE');
      });
    } catch {
      for (const id of ids) result.set(id, 'UNKNOWN');
    }
    return result;
  }

  private key(playerId: string): string {
    return `os:presence:${playerId}`;
  }
}
