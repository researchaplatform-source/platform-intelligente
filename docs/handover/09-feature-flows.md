# Feature Flows

End-to-end sequences for the five critical business paths in Researcha. Each links to detailed feature documentation.

---

## 1. Auth and roles

```mermaid
sequenceDiagram
    participant User
    participant SPA
    participant Supabase

    User->>SPA: Visit /signup
    SPA->>Supabase: auth.signUp email/password
    Supabase-->>SPA: User created + session
    Note over Supabase: Trigger creates profiles row app_role=user
    SPA->>Supabase: SELECT profiles, subscriptions
    SPA-->>User: Redirect to dashboard or home

    Note over Supabase: Admin promotes via SQL
    Supabase->>Supabase: UPDATE profiles SET app_role=admin

    User->>SPA: Visit /admin
    SPA->>SPA: RequireAdmin checks profile.app_role
    SPA-->>User: Admin console
```

**Key files:**

- [src/pages/SignupPage.jsx](../../src/pages/SignupPage.jsx), [LoginPage.jsx](../../src/pages/LoginPage.jsx)
- [src/context/AuthContext.jsx](../../src/context/AuthContext.jsx)
- [src/components/auth/RequireAdmin.jsx](../../src/components/auth/RequireAdmin.jsx)

**Roles:**

| Role | Access |
|------|--------|
| `user` | Subscriber dashboard, entitled content |
| `editor` | Staff content tools (FastAPI ingest, some admin pages) |
| `admin` | Full admin console including platform settings |

---

## 2. Report purchase (RIB manual payment)

```mermaid
sequenceDiagram
    participant User
    participant SPA
    participant Supabase
    participant Admin
    participant EmailJS

    User->>SPA: Select report → /checkout
    SPA->>Supabase: Read bank_rib from platform_settings
    SPA-->>User: Display RIB + upload form
    User->>SPA: Upload receipt + submit
    SPA->>Supabase: INSERT payment_requests
    SPA->>Supabase: Upload to payment-receipts bucket
    SPA->>EmailJS: Notify admin (browser)
    SPA->>Supabase: INSERT in_app_notification

    Admin->>SPA: /admin/payments → Pending tab
    Admin->>SPA: Approve request
    SPA->>Supabase: UPDATE payment_requests status=approved
    SPA->>Supabase: UPSERT user_report_entitlements source=purchase
    SPA->>EmailJS: Notify user approved

    User->>SPA: /reports/:id/read
    SPA->>Supabase: has_report_entitlement → true
    SPA-->>User: Secure PDF viewer
```

**Key files:**

- [src/pages/CheckoutPage.jsx](../../src/pages/CheckoutPage.jsx)
- [src/lib/paymentReceiptUpload.js](../../src/lib/paymentReceiptUpload.js)
- [src/lib/platformSettings.js](../../src/lib/platformSettings.js)
- [src/pages/admin/AdminPaymentsPage.jsx](../../src/pages/admin/AdminPaymentsPage.jsx)
- [src/lib/reportAccess.js](../../src/lib/reportAccess.js)
- [src/components/report/SecureReportPdfViewer.jsx](../../src/components/report/SecureReportPdfViewer.jsx)

**Detail:** [../features/payments-rib-flow.md](../features/payments-rib-flow.md)

---

## 3. Sector subscription

```mermaid
sequenceDiagram
    participant User
    participant SPA
    participant Supabase
    participant Admin

    User->>SPA: /pricing → select sector(s)
    SPA->>SPA: Navigate to /checkout with sector bundle
    User->>SPA: Pay via RIB + upload receipt
    SPA->>Supabase: INSERT payment_requests kind=sector or sector_bundle

    Admin->>SPA: Approve in /admin/payments
    SPA->>Supabase: UPSERT user_report_entitlements sector_id set

    User->>SPA: Browse sector reports
    SPA->>Supabase: has_report_entitlement for any report in sector
    SPA-->>User: Full access to sector catalogue
```

**Key files:**

- [src/pages/PricingPage.jsx](../../src/pages/PricingPage.jsx)
- [src/pages/CheckoutPage.jsx](../../src/pages/CheckoutPage.jsx)
- Migration: `20260529120000_payment_sector_bundle.sql`

**Entitlement model:** Sector-level row in `user_report_entitlements` grants access to all reports in that sector via `has_report_entitlement()`.

---

## 4. AI RAG chat

```mermaid
sequenceDiagram
    participant User
    participant SPA
    participant FastAPI
    participant Supabase
    participant Gemini
    participant Groq

    User->>SPA: /ai → type message
    SPA->>FastAPI: POST /v1/chat Bearer JWT stream=true
    FastAPI->>Supabase: Verify JWT, get allowed report IDs
    FastAPI->>FastAPI: Check monthly quota ai_quota

    alt Has entitled reports
        FastAPI->>Gemini: Embed query
        FastAPI->>Supabase: match_report_chunks RPC
        FastAPI->>Groq: Generate with chunk context
    else No reports entitled
        FastAPI->>FastAPI: web_search DuckDuckGo/Tavily
        FastAPI->>Groq: Generate with web context
    end

    Groq-->>FastAPI: Token stream
    FastAPI-->>SPA: SSE token events
    SPA->>Supabase: Persist ai_conversations + ai_messages
    SPA-->>User: Render streamed answer + sources
```

**Key files:**

- [src/pages/AIAgentPage.jsx](../../src/pages/AIAgentPage.jsx)
- [src/lib/aiApi.js](../../src/lib/aiApi.js)
- [src/lib/aiChats.js](../../src/lib/aiChats.js)
- [backend/app/services/rag.py](../../backend/app/services/rag.py)
- [backend/app/services/ai_quota.py](../../backend/app/services/ai_quota.py)

**Admin controls:** `/admin/ai` — enable/disable chat, set tier limits via `platform_settings.ai_settings`.

**Detail:** [../features/pdf-ingest-rag-pipeline.md](../features/pdf-ingest-rag-pipeline.md), [../deployment/architecture-ai-backend.md](../deployment/architecture-ai-backend.md)

---

## 5. PDF ingest for RAG

```mermaid
sequenceDiagram
    participant Admin
    participant SPA
    participant Supabase
    participant FastAPI
    participant Gemini

    Admin->>SPA: /admin/reports/:id → upload PDF
    SPA->>Supabase: Store in report-pdfs bucket
    SPA->>Supabase: UPDATE report_assets paths

    Admin->>SPA: Click "Ingest for AI"
    SPA->>FastAPI: POST /v1/reports/{id}/ingest Bearer JWT
    FastAPI->>Supabase: Download PDF service role
    FastAPI->>FastAPI: Extract text, chunk
    loop Each chunk
        FastAPI->>Gemini: Create embedding
        FastAPI->>Supabase: INSERT report_chunks
    end
    FastAPI-->>SPA: chunks_written count

    Note over Supabase: Entitled users can now RAG query this report
```

**Key files:**

- [src/pages/admin/AdminReportEditPage.jsx](../../src/pages/admin/AdminReportEditPage.jsx)
- [src/lib/adminReportPdf.js](../../src/lib/adminReportPdf.js)
- [backend/app/services/pdf_pipeline.py](../../backend/app/services/pdf_pipeline.py)
- [backend/app/api/ingest.py](../../backend/app/api/ingest.py)

**Prerequisites:** `GOOGLE_API_KEY` on Railway, PDF uploaded to storage, staff JWT.

**Detail:** [../features/pdf-ingest-rag-pipeline.md](../features/pdf-ingest-rag-pipeline.md), [../features/supabase-report-pdfs-setup.md](../features/supabase-report-pdfs-setup.md)

---

## Secondary flows (brief)

| Flow | Entry | Doc |
|------|-------|-----|
| Corporate inquiry | Homepage `/#corporate` form | [src/lib/corporateMessage.js](../../src/lib/corporateMessage.js) → `/admin/corporate` |
| Blog publish | `/admin/blog` | Standard Supabase CRUD on `blog_posts` |
| Payment email (Mailjet) | Edge function on status change | [../features/payment-notifications-setup.md](../features/payment-notifications-setup.md) |
| imgBB image upload | Admin report/sector forms | [../features/imgbb-uploads-setup.md](../features/imgbb-uploads-setup.md) |
| Account cancellation | Dashboard settings | [src/lib/accountActions.js](../../src/lib/accountActions.js) |

---

## Week 1 onboarding exercises

Recommended for new team members to trace these flows in a local environment:

1. **Auth:** Sign up → promote admin in SQL → access `/admin`
2. **Payment:** Configure RIB → submit test payment → approve → read PDF
3. **RAG:** Upload report PDF → ingest → ask AI a question about report content
4. **Sector sub:** Complete pricing wizard → approve sector payment → verify library access

See [01-getting-started.md](01-getting-started.md) for local setup.
