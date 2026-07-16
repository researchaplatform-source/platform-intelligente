# Routes and Pages

Canonical route table derived from [src/App.jsx](../../src/App.jsx). **38 page components** exist; some routes redirect rather than render a page.

Last synced with codebase: July 2026.

---

## Public routes

| Path | Component | Auth | Notes |
|------|-----------|------|-------|
| `/` | `HomePage.jsx` | — | Marketing home |
| `/pricing` | `PricingPage.jsx` | — | Sector subscription wizard |
| `/login` | `LoginPage.jsx` | — | User login |
| `/admin/login` | `AdminLoginPage.jsx` | — | Admin login entry |
| `/signup` | `SignupPage.jsx` | — | Registration |
| `/forgot-password` | `ForgotPasswordPage.jsx` | — | Password reset |
| `/sectors` | `SectorsListingPage.jsx` | — | Sector catalogue |
| `/sectors/:id` | `SectorDetailPage.jsx` | — | Sector detail |
| `/reports` | `ReportsListingPage.jsx` | — | Report catalogue |
| `/reports/:id` | `ReportDetailPage.jsx` | — | Report detail + preview |
| `/ai` | `AIAgentPage.jsx` | — | AI assistant (chat requires login for quota) |
| `/blog` | `BlogListingPage.jsx` | — | Blog listing |
| `/blog/:slug` | `BlogPostPage.jsx` | — | Blog article |
| `/checkout` | `CheckoutPage.jsx` | — | RIB payment + receipt upload |
| `/terms` | `TermsPage.jsx` | — | Terms of service |
| `/privacy` | `PrivacyPage.jsx` | — | Privacy policy |

---

## Authenticated routes

| Path | Component | Guard | Notes |
|------|-----------|-------|-------|
| `/reports/:id/read` | `ReportReadPage.jsx` | `RequireAuth` | Secure full PDF viewer |
| `/profile` | `ProfilePage.jsx` | `RequireAuth` | User profile |
| `/my-reports` | `MyReportsPage.jsx` | `RequireAuth` | Purchased/entitled reports |

---

## Dashboard routes (`/dashboard/*`)

Layout: `DashboardLayout.jsx` — guard: `RequireAuth`

| Path | Component | Notes |
|------|-----------|-------|
| `/dashboard` | `DashboardOverviewPage.jsx` | Index — overview |
| `/dashboard/library` | `DashboardLibraryPage.jsx` | Entitled report library |
| `/dashboard/billing` | `DashboardBillingPage.jsx` | Plan and billing |
| `/dashboard/payments` | `DashboardPaymentsPage.jsx` | Payment history |
| `/dashboard/settings` | `DashboardSettingsPage.jsx` | Account settings |

### Dashboard redirects (not implemented)

| Path | Redirects to |
|------|--------------|
| `/dashboard/reports` | `/dashboard/library` |
| `/dashboard/watchlist` | `/dashboard` |
| `/dashboard/activity` | `/dashboard` |
| `/dashboard/statistics` | `/dashboard` |

---

## Admin routes (`/admin/*`)

Layout: `AdminLayout.jsx` — guard: `RequireAdmin` (`profiles.app_role === 'admin'`)

| Path | Component | Notes |
|------|-----------|-------|
| `/admin` | `AdminOverviewPage.jsx` | Overview + GA embed |
| `/admin/reports` | `AdminReportsPage.jsx` | Report list |
| `/admin/reports/new` | `AdminReportNewPage.jsx` | Create report |
| `/admin/reports/:reportId` | `AdminReportEditPage.jsx` | Edit report + PDF ingest |
| `/admin/sectors` | `AdminSectorsPage.jsx` | Sector CRUD + pricing |
| `/admin/blog` | `AdminBlogPage.jsx` | Blog CRUD |
| `/admin/users` | `AdminUsersPage.jsx` | User management |
| `/admin/audit` | `AdminAuditPage.jsx` | Audit log |
| `/admin/payments` | `AdminPaymentsPage.jsx` | Payment moderation |
| `/admin/corporate` | `AdminCorporateInboxPage.jsx` | Corporate inquiries |
| `/admin/storage` | `AdminStoragePage.jsx` | Storage inventory |
| `/admin/settings` | `AdminSettingsPage.jsx` | Platform settings (RIB) |
| `/admin/ai` | `AdminAiSettingsPage.jsx` | AI platform settings |

### Admin redirects (removed / not built)

| Path | Redirects to |
|------|--------------|
| `/admin/import` | `/admin` |
| `/admin/promotions` | `/admin` |
| `/admin/analytics` | `/admin` |

---

## Redirect-only routes

| Path | Target | Notes |
|------|--------|-------|
| `/search` | `/reports` | `SearchPage.jsx` exists but is **not mounted** |
| `/methodology` | `/#methodology` | Homepage hash section |
| `/corporate` | `/#corporate` | Homepage hash section |
| `*` (catch-all) | `/` | Unknown paths |

---

## French URL aliases

| French path | Redirects to |
|-------------|--------------|
| `/tarifs` | `/pricing` |
| `/rapports` | `/reports` |
| `/secteurs` | `/sectors` |
| `/secteurs/:id` | `/sectors/:id` (via `RedirectSecteur`) |

---

## Page file inventory

All files under `src/pages/`:

### Root (`src/pages/`)

```
AdminLoginPage.jsx
AIAgentPage.jsx
BlogListingPage.jsx
BlogPostPage.jsx
CheckoutPage.jsx
ForgotPasswordPage.jsx
HomePage.jsx
LoginPage.jsx
MyReportsPage.jsx
PricingPage.jsx
PrivacyPage.jsx
ProfilePage.jsx
ReportDetailPage.jsx
ReportReadPage.jsx
ReportsListingPage.jsx
SearchPage.jsx          ← exists, route redirects to /reports
SectorDetailPage.jsx
SectorsListingPage.jsx
SignupPage.jsx
TermsPage.jsx
```

### Dashboard (`src/pages/dashboard/`)

```
DashboardBillingPage.jsx
DashboardLibraryPage.jsx
DashboardOverviewPage.jsx
DashboardPaymentsPage.jsx
DashboardSettingsPage.jsx
```

### Admin (`src/pages/admin/`)

```
AdminAiSettingsPage.jsx
AdminAuditPage.jsx
AdminBlogPage.jsx
AdminCorporateInboxPage.jsx
AdminOverviewPage.jsx
AdminPaymentsPage.jsx
AdminReportEditPage.jsx
AdminReportNewPage.jsx
AdminReportsPage.jsx
AdminSectorsPage.jsx
AdminSettingsPage.jsx
AdminStoragePage.jsx
AdminUsersPage.jsx
```

**Total: 38 page files** (36 mounted + 1 redirect-only SearchPage + routes use Navigate for stubs).

---

## Layouts and guards

| File | Role |
|------|------|
| [src/layouts/DashboardLayout.jsx](../../src/layouts/DashboardLayout.jsx) | Dashboard shell |
| [src/layouts/AdminLayout.jsx](../../src/layouts/AdminLayout.jsx) | Admin shell |
| [src/components/auth/RequireAuth.jsx](../../src/components/auth/RequireAuth.jsx) | Auth gate |
| [src/components/auth/RequireAdmin.jsx](../../src/components/auth/RequireAdmin.jsx) | Admin gate |
| [src/components/motion/SiteMotionShell.jsx](../../src/components/motion/SiteMotionShell.jsx) | Page transitions wrapper |

---

## Related docs

- [03-frontend.md](03-frontend.md) — frontend structure
- [../product/dashboard-admin-specs.md](../product/dashboard-admin-specs.md) — target specs per admin/dashboard page
- [10-known-gaps-and-backlog.md](10-known-gaps-and-backlog.md) — unimplemented routes
