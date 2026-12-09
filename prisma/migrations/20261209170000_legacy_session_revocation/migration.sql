ALTER TABLE "customer_sessions" ADD COLUMN "source_access_token_id" TEXT;
ALTER TABLE "customer_sessions" ADD CONSTRAINT "customer_sessions_source_access_token_id_fkey" FOREIGN KEY ("source_access_token_id") REFERENCES "access_tokens"("id") ON DELETE CASCADE ON UPDATE CASCADE;
