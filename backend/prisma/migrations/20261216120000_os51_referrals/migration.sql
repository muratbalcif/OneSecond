-- OS-51 invite-a-friend (additive only).
CREATE TABLE "ReferralRedemption" (
    "inviteeId" UUID NOT NULL,
    "inviterId" UUID NOT NULL,
    "code" VARCHAR(16) NOT NULL,
    "createdAt" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "ReferralRedemption_pkey" PRIMARY KEY ("inviteeId")
);
CREATE INDEX "ReferralRedemption_inviterId_createdAt_idx" ON "ReferralRedemption"("inviterId", "createdAt");
