ALTER TABLE "contacts"
  ADD COLUMN "product_updates" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN "product_updates_changed_at" TIMESTAMP(3);

CREATE TABLE "customer_challenges" (
  "id" TEXT NOT NULL PRIMARY KEY, "email" TEXT NOT NULL, "first_name" TEXT,
  "product_updates" BOOLEAN, "code_hash" TEXT NOT NULL, "attempts" INTEGER NOT NULL DEFAULT 0,
  "expires_at" TIMESTAMP(3) NOT NULL, "consumed_at" TIMESTAMP(3), "delivered_at" TIMESTAMP(3),
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX "customer_challenges_email_created_at_idx" ON "customer_challenges"("email", "created_at");

CREATE TABLE "customer_sessions" (
  "id" TEXT NOT NULL PRIMARY KEY, "contact_id" TEXT NOT NULL, "token_hash" TEXT NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP, "expires_at" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "customer_sessions_contact_id_fkey" FOREIGN KEY ("contact_id") REFERENCES "contacts"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "customer_sessions_token_hash_key" ON "customer_sessions"("token_hash");
CREATE INDEX "customer_sessions_contact_id_idx" ON "customer_sessions"("contact_id");
CREATE INDEX "customer_sessions_expires_at_idx" ON "customer_sessions"("expires_at");

CREATE TABLE "coach_workspaces" (
  "contact_id" TEXT NOT NULL PRIMARY KEY, "draft_text" TEXT NOT NULL DEFAULT '', "guide" JSONB NOT NULL,
  "version" INTEGER NOT NULL DEFAULT 0, "score" JSONB, "scored_prompt" TEXT, "updated_at" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "coach_workspaces_contact_id_fkey" FOREIGN KEY ("contact_id") REFERENCES "contacts"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE TABLE "prompt_revisions" (
  "id" TEXT NOT NULL PRIMARY KEY, "contact_id" TEXT NOT NULL, "request_id" TEXT NOT NULL,
  "text" TEXT NOT NULL, "score" JSONB NOT NULL, "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "prompt_revisions_contact_id_fkey" FOREIGN KEY ("contact_id") REFERENCES "contacts"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "prompt_revisions_contact_id_request_id_key" ON "prompt_revisions"("contact_id", "request_id");
CREATE INDEX "prompt_revisions_contact_id_created_at_idx" ON "prompt_revisions"("contact_id", "created_at");
CREATE TABLE "customer_rate_limits" (
  "key" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL DEFAULT 1, "expires_at" TIMESTAMP(3) NOT NULL
);
CREATE INDEX "customer_rate_limits_expires_at_idx" ON "customer_rate_limits"("expires_at");
