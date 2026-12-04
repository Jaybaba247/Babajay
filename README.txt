RGM MARKETPLACE — RELEASE PACKAGE

DEPLOY
1. Open the existing Netlify project deploy page:
   https://app.netlify.com/projects/remarkable-bienenstitch-b31808/deploys
2. Choose the manual deploy / deploy manually area and upload this ZIP.
3. Wait for Netlify to show the deployment as Published/Ready.
4. Open https://remarkable-bienenstitch-b31808.netlify.app

DATABASE
The frontend is configured with the Supabase project URL and publishable key previously provided.
If listings/messages tables are missing or use different columns, run supabase_setup.sql in:
https://supabase.com/dashboard/project/obyqrpseqymfxvhgivvs/sql/new

WHAT WORKS IN THIS MVP
- Responsive marketplace homepage and category browsing
- Search and location/category filters
- Supabase email sign-up and login
- Create and publish listings
- Read public listings
- Send a basic message to a seller
- Basic row-level security for listings and messages

NOT YET IMPLEMENTED / NOT CLAIMED AS LIVE
- Payment gateway and escrow
- Order checkout, refunds and payment verification
- Delivery partner assignment and tracking
- Full inbox / real-time chat interface
- Admin dashboard, moderation and dispute management
These need provider credentials, business rules and testing before taking customer payments.

SECURITY
Only the Supabase publishable key is included. Never place a Supabase service-role key in frontend files.
