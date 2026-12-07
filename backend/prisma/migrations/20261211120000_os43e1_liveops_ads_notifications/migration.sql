-- OS-43E.1: additive only.
-- CreateTable
CREATE TABLE "NotificationWorkerRun" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "workerId" VARCHAR(64) NOT NULL,
    "startedAt" TIMESTAMP(3) NOT NULL,
    "finishedAt" TIMESTAMP(3) NOT NULL,
    "processed" INTEGER NOT NULL DEFAULT 0,
    "sent" INTEGER NOT NULL DEFAULT 0,
    "failed" INTEGER NOT NULL DEFAULT 0,
    "hookErrors" JSONB NOT NULL DEFAULT '[]',
    "error" VARCHAR(160),

    CONSTRAINT "NotificationWorkerRun_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "AdSsvRejection" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "code" VARCHAR(48) NOT NULL,
    "adUnit" VARCHAR(64),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AdSsvRejection_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "NotificationWorkerRun_startedAt_idx" ON "NotificationWorkerRun"("startedAt" DESC);

-- CreateIndex
CREATE INDEX "AdSsvRejection_createdAt_idx" ON "AdSsvRejection"("createdAt");
