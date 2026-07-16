# Frontend

React 19 SPA built with Vite 7, MUI 7, and Tailwind 4. This document maps the `src/` folder for the incoming team.

---

## Directory structure

```text
src/
├── main.jsx              App bootstrap (Router, Theme, Auth, i18n, GA)
├── App.jsx               Route table (canonical)
├── theme.js              MUI theme + AEM brand tokens
├── index.css / App.css   Global styles
├── context/
│   └── AuthContext.jsx   Session, profile, subscription, isAdmin
├── layouts/
│   ├── DashboardLayout.jsx
│   └── AdminLayout.jsx
├── pages/                38 page components (see 08-routes-and-pages.md)
├── components/           Reusable UI (grouped by domain)
├── lib/                  38 utility modules (Supabase, AI, payments, PDF…)
├── hooks/                Shared React hooks
├── i18n/config.js        i18next setup
├── locales/en.json       English strings
├── locales/fr.json       French strings
└── constants/            Static config (e.g. home imagery)
```

---

## Bootstrap ([main.jsx](../../src/main.jsx))

Wraps the app with:

1. `BrowserRouter`
2. MUI `ThemeProvider` + `CssBaseline`
3. `AuthProvider`
4. `./i18n/config` side-effect import
5. `GoogleAnalyticsRouteListener` (SPA page_view)
6. Framer Motion `LazyMotion`

---

## Routing

All routes are defined in [src/App.jsx](../../src/App.jsx). See [08-routes-and-pages.md](08-routes-and-pages.md) for the full table.

**Patterns:**

- Public pages render directly
- `RequireAuth` wraps dashboard, profile, my-reports, report read
- `RequireAdmin` wraps entire `/admin` tree
- `SiteMotionShell` wraps all routes for page transitions
- French aliases: `/tarifs`, `/rapports`, `/secteurs` → English paths

---

## Authentication

| File | Role |
|------|------|
| [src/context/AuthContext.jsx](../../src/context/AuthContext.jsx) | Session state, profile + subscription load, `signOut`, `refreshProfile` |
| [src/lib/supabaseClient.js](../../src/lib/supabaseClient.js) | Singleton Supabase browser client (anon key) |
| [src/lib/supabaseSession.js](../../src/lib/supabaseSession.js) | Fresh access token for FastAPI Bearer auth |
| [src/components/auth/RequireAuth.jsx](../../src/components/auth/RequireAuth.jsx) | Redirect unauthenticated users to `/login` |
| [src/components/auth/RequireAdmin.jsx](../../src/components/auth/RequireAdmin.jsx) | Gate admin routes; waits for `profileLoading` |

**Login/signup pages:** [LoginPage.jsx](../../src/pages/LoginPage.jsx), [SignupPage.jsx](../../src/pages/SignupPage.jsx) use `supabase.auth.signInWithPassword` / `signUp`.

---

## Layouts

| Layout | Path | Features |
|--------|------|----------|
| `DashboardLayout` | `/dashboard/*` | Sidebar nav, plan tier, `NotificationBell` |
| `AdminLayout` | `/admin/*` | Admin nav, `AdminStorageUsage`, `NotificationBell` |

Public pages use shared [Header.jsx](../../src/components/Header.jsx) and [Footer.jsx](../../src/components/Footer.jsx).

---

## Component folders

| Folder | Purpose | Key files |
|--------|---------|-----------|
| `components/ai/` | AI assistant UI | `AIChatBar`, `AISidebar`, `AIMessageBubble`, `AIChartBlock` |
| `components/admin/` | Admin widgets | `AdminStorageUsage`, `AdminGoogleAnalyticsEmbed`, `PlatformTrafficLineChart` |
| `components/report/` | PDF viewing | `SecureReportPdfViewer`, `ReportFirstPagePdfPreview` |
| `components/reports/` | Catalogue UI | `ReportCatalogCard`, `ReportCatalogFilters` |
| `components/home/` | Homepage sections | `HomeHero`, `SectorsCarousel`, `HomeMarketCards` |
| `components/motion/` | Page transitions | `SiteMotionShell`, `AnimatedOutlet`, `MotionPage` |
| `components/search/` | Header search | `LiveCatalogSearch` |
| `components/notifications/` | In-app alerts | `NotificationBell` |
| `components/shell/` | Shared UI | `EmptyState` |
| `components/auth/` | Route guards | `RequireAuth`, `RequireAdmin` |

---

## Lib modules (`src/lib/` — 38 files)

Grouped by domain. Import from pages/components as needed.

### Supabase & session

| Module | Purpose |
|--------|---------|
| `supabaseClient.js` | `getSupabase()` singleton with auth lock (Strict Mode safe) |
| `supabaseSession.js` | `getFreshAccessToken()` for AI API Bearer header |

### AI

| Module | Purpose |
|--------|---------|
| `aiApi.js` | Chat streaming/non-streaming calls to FastAPI `/v1/chat` |
| `aiChats.js` | Persist conversations/messages to Supabase |
| `aiUsage.js` | Client-side quota display helpers |
| `aiPlatformSettings.js` | Read public AI settings from `platform_settings` |
| `adminAiApi.js` | Admin AI overview fetch |

### Reports & PDF

| Module | Purpose |
|--------|---------|
| `reportAccess.js` | Check user entitlements for a report |
| `reportPdfAccess.js` | Resolve preview vs full PDF URLs |
| `reportPdfStorage.js` | Upload/download report PDFs to Supabase Storage |
| `adminReportPdf.js` | Admin PDF upload + ingest trigger |
| `pdfCompress.js` | Client-side PDF compression before upload |
| `pdfjsWorker.js` | pdf.js worker URL for react-pdf |
| `pdfPageFit.js` | PDF viewer layout helpers |
| `reportPath.js` | URL builders for report routes |
| `reportCatalogFilter.js` | Client-side catalogue filtering |
| `popularReports.js` | Fetch popular reports RPC |
| `reportPriceUnits.js` | Price display formatting |

### Payments

| Module | Purpose |
|--------|---------|
| `platformSettings.js` | Read/write bank RIB settings |
| `paymentReceiptUpload.js` | Upload receipt to `payment-receipts` bucket |
| `paymentNotify.js` | Trigger in-app payment notifications |
| `emailjsPaymentNotify.js` | Browser EmailJS for payment emails |
| `paymentEmailContent.js` | Email template content builders |
| `paymentRequestDisplay.js` | Format payment request rows for UI |

### Catalogue & search

| Module | Purpose |
|--------|---------|
| `catalogSearch.js` | Live search across reports/sectors |
| `slugify.js` | URL slug generation |
| `moneyFormat.js` | DZD/currency formatting |
| `sampleSize.js` | Methodology sample-size calculator (homepage) |

### Media & storage

| Module | Purpose |
|--------|---------|
| `imgbbUpload.js` | Upload report/sector images via imgBB (dev proxy `/__imgbb`) |
| `blogSourceUpload.js` | Blog attachment uploads |
| `storageQuota.js` | Admin storage meter calculations |
| `adminStorageInventory.js` | Admin storage inventory RPC wrapper |

### Admin & ops

| Module | Purpose |
|--------|---------|
| `adminAudit.js` | Write/read admin audit log entries |
| `notifications.js` | In-app notification CRUD |
| `corporateMessage.js` | Submit corporate inquiry form |
| `accountActions.js` | Cancel subscription, delete account RPCs |
| `gtag.js` | Google Analytics 4 init and events |

### Utilities

| Module | Purpose |
|--------|---------|
| `cn.js` | Class name helper |

---

## Data access patterns

| Need | Approach |
|------|----------|
| CRUD on catalogue, profile, payments | Direct Supabase client + RLS |
| AI chat | FastAPI via `aiApi.js` (Bearer JWT) |
| PDF ingest (admin) | FastAPI via `adminReportPdf.js` |
| Image uploads | imgBB API (client-side key) |
| Payment emails | EmailJS from browser (see feature docs) |

**Rule:** Never put `service_role` key in frontend code.

---

## Internationalization

- Config: [src/i18n/config.js](../../src/i18n/config.js)
- Locales: [src/locales/en.json](../../src/locales/en.json), [src/locales/fr.json](../../src/locales/fr.json)
- Detection: browser language + `localStorage` key `researcha-lang`
- Switcher: [LanguageSwitcher.jsx](../../src/components/LanguageSwitcher.jsx) in header
- [I18nHtmlLang.jsx](../../src/components/I18nHtmlLang.jsx) sets `<html lang>`

**Coverage gap:** Dashboard and admin pages are partially hardcoded English. Extend `useTranslation()` when touching those pages.

---

## Styling

| Layer | Usage |
|-------|-------|
| MUI | Components, theme, layout grids |
| Tailwind 4 | Utility classes alongside MUI |
| Framer Motion | Page transitions, card hover, AI animations |
| [theme.js](../../src/theme.js) | AEM brand colors, typography |
| [context/aem-design-tokens.json](../../context/aem-design-tokens.json) | Design token reference |

Design guidelines: [../design/design-system-v2.md](../design/design-system-v2.md).

---

## Dev tooling

| File | Notes |
|------|-------|
| [vite.config.js](../../vite.config.js) | `/__ai` and `/__imgbb` dev proxies |
| [vercel.json](../../vercel.json) | Production SPA rewrite + AI proxy |
| `eslint.config.js` | ESLint 9 flat config |

---

## Pages inventory

38 page files under `src/pages/` — full route mapping in [08-routes-and-pages.md](08-routes-and-pages.md).

Notable unmounted page: [SearchPage.jsx](../../src/pages/SearchPage.jsx) exists but `/search` redirects to `/reports`.

---

## Related docs

- [08-routes-and-pages.md](08-routes-and-pages.md) — route table
- [09-feature-flows.md](09-feature-flows.md) — end-to-end flows
- [../design/frontend-design-todo.md](../design/frontend-design-todo.md) — UI polish backlog
