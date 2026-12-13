# RGM Marketplace

Mobile-friendly local marketplace for discovering and listing products and services across Delta State and neighbouring states.

## Included in the current MVP

- Public marketplace listings with category, location, text search and price sorting.
- Supabase email/password sign-up and login.
- Seller listing creation with optional JPG, PNG or WebP image upload.
- Seller's own listing management.
- Buyer-to-seller messaging and inbox replies.
- Installable PWA shell with offline static-page fallback.
- Row-level security policies for listings, messages and listing images.

## Existing project services

- Frontend repository: https://github.com/Jaybaba247/Babajay
- Supabase project ref: `obyqrpseqymfxvhgivvs`
- Existing Netlify site: https://remarkable-bienenstitch-b31808.netlify.app/

## Database setup

1. Open the existing Supabase project and its SQL Editor.
2. Run the complete `supabase_setup.sql` script.
3. In Supabase Authentication settings, configure the site URL and allowed redirect URLs to the deployed marketplace URL.
4. Confirm email sign-up works, then test a buyer account and a seller account.
5. Confirm that listings, image uploads and messages work with RLS enabled.

The SQL script is intended to be repeatable, but an existing database may have older tables with different columns. Review any SQL errors rather than assuming the schema was updated.

## Deployment status\n\nThe current Vercel production deployment is available at https://rgm-marketplace.vercel.app. The deployment was uploaded directly from the repository source; automatic GitHub-to-Vercel deployments have not been verified. The existing Netlify site has not been changed.\n\n## New release capabilities\n\n- Seller listing editing and deletion.\n- Hotel/stay booking requests with seller acceptance or rejection. Booking requests are not confirmed reservations until the hotel accepts them.\n- Delivery-partner account registration and pending verification; administrators can verify partners.\n- Paystack initialization and server-side verification Edge Functions. Add `PAYSTACK_SECRET_KEY` to Supabase Edge Function secrets before enabling live online payments. Never put the secret in browser code or GitHub.\n- Admin listing moderation and delivery-partner verification screens (visible only to accounts whose database role is `admin`).\n\n## Current limitations — not yet a full commerce release

The app now supports marketplace discovery, seller listing management, buyer orders, seller messaging, hotel booking requests, delivery-partner onboarding and admin moderation controls. Paystack checkout is implemented server-side but cannot process real transactions until the merchant secret is added to Supabase Edge Function secrets and tested with the merchant account. Automated delivery dispatch/tracking, hotel room inventory/availability calendars, refunds/escrow and live merchant settlement are not yet implemented. Never treat a booking request as a confirmed reservation or an order request as paid.

## Publishing

The existing Netlify site remains live. Netlify currently reports that production deployments and Agent Runners are paused because the team has exhausted deployment credits. GitHub code changes can be committed while this restriction remains, but they will not appear on the live Netlify site until a deployment is allowed or an alternative host is configured.

## Security notes

- The Supabase browser key in `app.js` must be a publishable/anon key only, never a service-role key.
- Keep Row Level Security enabled. Never expose service-role credentials in browser code.
- Configure authentication redirect URLs for the final production domain.
- Test access using separate buyer and seller accounts before public launch.
