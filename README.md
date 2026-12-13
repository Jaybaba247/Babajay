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

## Deployment status\n\nThe current Vercel production deployment is available at https://rgm-marketplace.vercel.app. The deployment was uploaded directly from the repository source; automatic GitHub-to-Vercel deployments have not been verified. The existing Netlify site has not been changed.\n\n## Current limitations — not yet a full commerce release

The current code is a marketplace discovery, seller-contact and order-request MVP. It does **not** yet implement payment processing, checkout/orders, refunds, escrow, delivery-partner assignment or tracking, hotel room/event booking, or an admin moderation dashboard. Those features require confirmed business rules, provider credentials and database setup; the app must not pretend a payment or booking has happened when it has not.

## Publishing

The existing Netlify site remains live. Netlify currently reports that production deployments and Agent Runners are paused because the team has exhausted deployment credits. GitHub code changes can be committed while this restriction remains, but they will not appear on the live Netlify site until a deployment is allowed or an alternative host is configured.

## Security notes

- The Supabase browser key in `app.js` must be a publishable/anon key only, never a service-role key.
- Keep Row Level Security enabled. Never expose service-role credentials in browser code.
- Configure authentication redirect URLs for the final production domain.
- Test access using separate buyer and seller accounts before public launch.
