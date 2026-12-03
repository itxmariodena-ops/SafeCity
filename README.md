# SafeCity — Civic Response Network

A full-stack university project for civic incident reporting, private report tracking and an administrator operations console. The citizen portal is light-themed; the operations console uses a dark command-center interface.

## Branding note

The public-facing product name is **SafeCity**. The public brand is SafeCity. Internal client and database identifiers use `CIVORA` / `civora`; these identifiers are intentionally consistent across the JavaScript and SQL files.

## What's included

- Responsive citizen portal and new SafeCity visual identity (custom SVG logo and favicon).
- Incident reporting with category, priority, location, description, and required reporter full name and email.
- Interactive OpenStreetMap location picker and browser geolocation (optional; requires user permission).
- Supabase PostgreSQL persistence shared across devices.
- Private tracking credentials: a random token is generated in the browser; only its SHA-256 hash is stored in the database.
- Citizen tracking RPC that returns a report only when both the reference and private token match.
- Supabase Auth administrator login; no hardcoded demo credentials.
- Admin-only report listing and status updates, search and filters.
- Realtime refresh of the operations console when reports change.
- Status-change audit history table.
- Accessible focus states, reduced-motion support, responsive layouts and validation.

## Zero-cost architecture

- **Hosting:** Cloudflare Workers static deployment (current public URL uses the `workers.dev` hostname).
- **Database and authentication:** Supabase free plan.
- **Map:** Leaflet + OpenStreetMap tiles.
- **Fonts:** Google Fonts (DM Sans and Manrope).
- **Icons and logo:** Inline SVG / custom SVG assets.

The current live site is https://safecity.itx-mario-dena.workers.dev/. It uses a Cloudflare-provided `workers.dev` hostname, so no paid domain is required. Free-plan quotas, availability and provider policies can change; check current provider terms before relying on them.

## 1. Create the Supabase project

1. The linked SafeCity Supabase project is already created and the initial schema has been applied.
2. The frontend configuration in `config.js` is already connected to that project using its public publishable key.
3. If you create a fresh Supabase project later, open **SQL Editor**, run `schema.sql`, then replace the URL and publishable key in `config.js`.

```js
window.CIVORA_CONFIG = {
  SUPABASE_URL: 'https://YOUR-REAL-PROJECT.supabase.co',
  SUPABASE_ANON_KEY: 'YOUR_REAL_ANON_OR_PUBLISHABLE_KEY'
};
```

The configured publishable key is intended for browser use with Row Level Security. **Never put the `service_role` / secret key in `config.js`, HTML, JavaScript, GitHub or Cloudflare Pages.**

## 2. Create the first administrator

1. In Supabase, open **Authentication → Users**.
2. Choose **Add user** and create the administrator's email/password. Do not enable public sign-up for this project unless you intentionally want public account creation.
3. Copy the new user's UUID.
4. In **SQL Editor**, run the following, replacing the UUID (the schema is already installed in the linked project):

```sql
insert into public.profiles (id, role)
values ('PASTE-AUTH-USER-UUID-HERE', 'admin')
on conflict (id) do update set role = 'admin';
```

5. Open `admin.html` and sign in with that account. Other accounts are denied access unless their `profiles.role` is `admin`.

The administrator role is stored in the database, not in browser code. Do not grant the role to untrusted users.

## 3. Run locally

You can use VS Code Live Server, or any static HTTP server. Do not rely on opening the HTML file as `file://` because browser security and geolocation APIs work more reliably on localhost/HTTPS.

Example with Python:

```bash
cd SafeCity
python -m http.server 8000
```

Open http://localhost:8000. Configure the Supabase URL/key first. The map may require internet access to load OpenStreetMap tiles.

## 4. Current Cloudflare deployment

- Public portal: https://safecity.itx-mario-dena.workers.dev/
- Operations portal: https://safecity.itx-mario-dena.workers.dev/admin
- The live hostname is a Cloudflare Worker (`workers.dev`), not a `pages.dev` URL.
- This repository currently contains no `wrangler.toml` / `wrangler.jsonc` deployment configuration and no GitHub Actions deployment workflow. Therefore, do not assume that a GitHub commit automatically updates the live Worker.
- Publish frontend changes using the existing SafeCity Worker deployment configuration in the Cloudflare dashboard. Verify the Worker and its static asset configuration before changing deployment settings; do not create a replacement deployment blindly.
- Database migrations are applied separately to the linked Supabase project. Updating a SQL file in GitHub does not apply it to Supabase automatically.

## 5. Security model

- Public visitors cannot select report rows directly from the database.
- Public report creation is restricted to the `submit_civora_report` database function, which validates accepted values and requires reporter name and email.
- Public report tracking uses the report reference **and** a high-entropy private tracking token. The database stores only the token hash.
- Administrator access uses Supabase Auth plus a database-backed `profiles.role = 'admin'` check and Row Level Security.
- Admin status changes are written to `report_status_history`.
- The frontend contains only the public anon/publishable key. RLS and RPC permissions enforce access boundaries.

For a production deployment beyond a university demonstration, add abuse prevention (rate limiting / CAPTCHA), retention and privacy policies, monitoring, backups, email notifications, and a formal security review. Do not collect more personal data than needed.

## 6. Important project limitations

SafeCity is an incident intake and tracking demonstration. It does **not** contact, notify or dispatch police, fire, ambulance or other emergency agencies. It has no emergency-service integration or guaranteed response SLA. A citizen should call the local emergency number immediately in a real emergency.

OpenStreetMap map tiles are provided under the OpenStreetMap tile usage policy and should not be bulk-downloaded or used for offline caching. Free hosting/database plans have quotas and may pause or change. The application is not intended for life-critical production use.

## Project structure

```text
SafeCity/
├── index.html
├── admin.html
├── privacy.html
├── styles.css
├── logo.svg
├── favicon.svg
├── config.js
├── client.js
├── public.js
├── admin.js
└── schema.sql
```

## Troubleshooting

- **“Connect your free Supabase project first”** — replace placeholders in `config.js`.
- **Admin sign-in works but access is denied** — verify the authenticated user's UUID has a row in `public.profiles` with `role = 'admin'`, and confirm the authenticated role has the required table grants. RLS still restricts the rows to the signed-in admin.
- **Reports do not appear in the admin console** — check that `schema.sql` ran successfully and the admin user has the correct role.
- **Realtime does not refresh** — confirm `reports` is included in the `supabase_realtime` publication; the SQL script attempts to add it.
- **A citizen cannot track a report** — both the exact report reference and private tracking token are required. The token is shown once after submission; it cannot be recovered by an administrator from the database because only its hash is stored.
- **Map does not load** — check the internet connection and browser console. The map is an optional convenience; the location text field remains available.
