import type { Prisma } from '@prisma/client';

export const RISK_CODES = [
  'CONFIG_VERSION_MISMATCH','INVALID_EVIDENCE','IMPOSSIBLE_DURATION','ABNORMAL_REACTION',
  'DUPLICATE_SUBMISSION','SCORE_OUTLIER','REPEATED_REJECTIONS',
] as const;
export type RiskCode = typeof RISK_CODES[number];

export async function retainRisk(db: Pick<Prisma.TransactionClient,'competitiveRiskSignal'>, runId: string,
  code: RiskCode, evidence: Prisma.InputJsonObject) {
  await db.competitiveRiskSignal.createMany({data:{runId,code,evidence},skipDuplicates:true});
}

export function scoreOutlier(previous: number[], score: number) {
  if (previous.length<20) return null;
  const ordered = [...previous].sort((a,b)=>a-b);
  const median = ordered[Math.floor(ordered.length/2)]!;
  const distances = ordered.map(value=>Math.abs(value-median)).sort((a,b)=>a-b);
  const mad = distances[Math.floor(distances.length/2)]!;
  const threshold = median + Math.max(5,6*mad);
  return score > threshold ? {score,median,mad,threshold,baseline_size:previous.length} : null;
}
