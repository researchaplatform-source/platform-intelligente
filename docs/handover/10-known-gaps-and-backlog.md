# Known Gaps and Backlog

Current state of the Researcha codebase vs product intent. Updated July 2026 against actual code in `src/App.jsx`, migrations, and lib modules.

**Source of truth for routes:** [08-routes-and-pages.md](08-routes-and-pages.md)  
**Source of truth for architecture:** [02-architecture.md](02-architecture.md)

---

## Implemented since older docs were written

These were marked as stub/missing in `context/site-inventory-and-gaps.md` but are **now working**:

| Feature | Evidence |
|---------|----------|
| Supabase auth | [AuthContext.jsx](../../src/context/AuthContext.jsx), login/signup pages |
| RIB checkout | [CheckoutPage.jsx](../../src/pages/CheckoutPage.jsx), `payment_requests` migration |
| Payment admin moderation | [AdminPaymentsPage.jsx](../../src/pages/admin/AdminPaymentsPage.jsx) |
| Entitlement-gated PDF read | [ReportReadPage.jsx](../../src/pages/ReportReadPage.jsx), `has_report_entitlement()` |
| AI RAG chat | [AIAgentPage.jsx](../../src/pages/AIAgentPage.jsx), FastAPI `/v1/chat` |
| PDF ingest | Admin report editor + FastAPI ingest |
| Blog | Public + admin CRUD |
| Corporate inbox | Homepage form → [AdminCorporateInboxPage.jsx](../../src/pages/admin/AdminCorporateInboxPage.jsx) |
| Forgot password | [ForgotPasswordPage.jsx](../../src/pages/ForgotPasswordPage.jsx) |
| French URL aliases | `/tarifs`, `/rapports`, `/secteurs` in App.jsx |
| Header auth links | Profile/logout when signed in |
| In-app notifications | [NotificationBell.jsx](../../src/components/notifications/NotificationBell.jsx) |

---

## Open gaps (prioritized)

### High priority

| Gap | Current state | Suggested work |
|-----|---------------|----------------|
| Automated payments (Stripe/CIB/BaridiPay) | Schema has Stripe fields; only manual RIB flow works | Integrate payment gateway + webhooks → entitlements |
| Global search page | [SearchPage.jsx](../../src/pages/SearchPage.jsx) built; `/search` redirects to `/reports` | Wire route in App.jsx; connect to `catalogSearch.js` |
| Purchase success page | No `/purchase/success` route | Add confirmation page after checkout submit |
| Dashboard statistics | Route redirects to overview | Build `/dashboard/statistics` with plan-gated widgets |
| SEO / indexable pages | Pure SPA — public pages not SSR/SSG | Prerender or migrate catalogue to SSR framework |

### Medium priority

| Gap | Current state | Suggested work |
|-----|---------------|----------------|
| Watchlist UI | `watchlist_items` table + RLS exist; route redirects | Build `/dashboard/watchlist` page |
| Activity timeline | Route redirects | Build `/dashboard/activity` from `usage_events` |
| Admin import pipeline | Route redirects; `import_jobs` table exists | Rebuild bulk import or remove schema |
| Promotions admin | Route redirects; `promotions` table exists | Build promo code UI or deprecate table |
| Dedicated methodology page | `/methodology` → home hash | Standalone page or keep hash-only |
| Dedicated corporate page | `/corporate` → home hash | Standalone page or keep hash-only |
| Corporate multi-seat | Org schema exists | Seat management UI, org billing |
| Legal hub | Only `/terms`, `/privacy` | Add `/legal/*` routes if spec requires |
| About / contact pages | Footer links may 404 | Add routes or fix footer links |

### Low priority / polish

| Gap | Notes |
|-----|-------|
| i18n coverage | Dashboard/admin partially hardcoded EN |
| Pricing copy alignment | Ensure all copy reflects report subscriptions not "cloud storage" |
| PDF watermarking | Entitlement gating exists; full watermark pipeline not built |
| Advanced exports (Excel/PPT) | Spec mentions; not implemented |
| Newsletter / alerts | Not built |
| Admin analytics page | GA embed on overview; dedicated `/admin/analytics` redirects |

---

## Schema without UI

Tables/enums that exist in Postgres but have no or minimal frontend:

| Table | Status |
|-------|--------|
| `watchlist_items` | No UI |
| `import_jobs` | Admin route removed |
| `promotions` | Admin route removed |
| `user_search_history` | No UI |
| `payment_events` | Ready for Stripe webhooks — unused |

---

## Stale documentation (do not trust)

| Document | Problem | Use instead |
|----------|---------|-------------|
| `context/site-inventory-and-gaps.md` | Says auth/checkout unwired | This file + [08-routes-and-pages.md](08-routes-and-pages.md) |
| Old `docs/platform-pages-and-routes.md` | Lists removed dashboard pages | [08-routes-and-pages.md](08-routes-and-pages.md) |
| `context/PLATFORM_MASTER_CONTEXT` §4 capability map | Partially outdated status column | [09-feature-flows.md](09-feature-flows.md) + code |
| `docs/frontend-design-todo.md` | Many unchecked UI items | Still valid — [../design/frontend-design-todo.md](../design/frontend-design-todo.md) |

Archived copy: [../product/site-inventory-archived.md](../product/site-inventory-archived.md)

---

## Technical debt

| Item | Risk | Notes |
|------|------|-------|
| EmailJS in browser | Medium | Payment emails sent client-side — documented tradeoff |
| No TypeScript | Low | JSX only — consider gradual migration |
| FORINTERNS fork | Low | May drift from main app — treat separately |
| HTML prototypes folder | None | `researcha design pages and html code/` — not routed |
| Master context doc size | Low | 400+ lines — use handover docs for daily dev |

---

## Suggested week 1 onboarding tasks

For the incoming team:

| Day | Task |
|-----|------|
| 1 | Complete [01-getting-started.md](01-getting-started.md) local setup |
| 2 | Trace auth flow — signup, admin promotion, `/admin` access |
| 3 | Trace RIB payment — checkout → approve → read PDF |
| 4 | Trace RAG — ingest a PDF → ask AI about its content |
| 5 | Read [05-database-and-supabase.md](05-database-and-supabase.md); run `supabase db push` on a fresh project |

---

## Product roadmap themes (from spec)

For longer-term planning, see [../product/platform-overview.md](../product/platform-overview.md):

1. **Monetization** — automated payment gateways for Algeria (CIB, BaridiPay) + Stripe
2. **Subscriber dashboard** — statistics, watchlist, activity, exports
3. **SEO** — indexable public catalogue
4. **Corporate** — multi-seat orgs, consolidated billing
5. **AI** — higher tier quotas, citation improvements, export of AI summaries

---

## Related docs

- [10-known-gaps-and-backlog.md](10-known-gaps-and-backlog.md) — this file
- [../design/frontend-design-todo.md](../design/frontend-design-todo.md) — UI polish backlog
- [../product/dashboard-admin-specs.md](../product/dashboard-admin-specs.md) — target admin/dashboard specs
