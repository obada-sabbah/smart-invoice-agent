# Smart Invoice Agent | نظام الفواتير الذكي

An AI system that records **purchase invoices** for Saudi companies. An employee sends a photo or PDF of an invoice to a Telegram bot. The system reads it, checks the VAT details, saves it to Google Sheets and Google Drive, and sends reports.

نظام بالذكاء الاصطناعي بيسجّل **فواتير المشتريات** للشركات السعودية. الموظف بيصوّر الفاتورة وبيبعتها للبوت، والنظام بيقرأها، بيفحص الضريبة، بيحفظها بالشيت وعلى Drive، وبيبعت تقارير.

<p align="center">
  <img src="docs/demo.gif" alt="Smart Invoice Agent demo" width="720">
</p>

## How it works

```mermaid
flowchart LR
    A["📱 Employee<br/>sends invoice photo / PDF<br/>or a question (text / voice)"] --> B["🤖 Telegram bot"]
    B --> C{"n8n<br/>main workflow"}
    C --> Q["🔳 qr-decoder<br/>reads ZATCA QR"]
    C --> G["🧠 Gemini<br/>reads the invoice"]
    G -. "if it fails" .-> CL["🧠 Claude<br/>fallback"]
    Q --> V["✅ Checks<br/>buyer VAT · 15% · totals<br/>QR match · duplicates<br/>restricted VAT"]
    G --> V
    CL --> V
    V --> D["📁 Google Drive<br/>file archived by month"]
    D --> S["📊 Google Sheets<br/>one row per invoice"]
    S --> R["💬 Reply to employee"]
    C --> AG["💡 Q&A agent<br/>Claude + search tool"]
    AG --> S
    S --> W["🗓️ Reports workflow<br/>weekly · quarterly VAT (Excel)<br/>deadline reminder"]
    S --> DB["📈 Dashboard page"]
```

## Screenshots

| Employee sends an invoice | Ask questions in Arabic | Expenses dashboard |
|---|---|---|
| ![Bot](docs/bot-demo.jpg) | ![Agent](docs/agent-demo.jpg) | ![Dashboard](docs/dashboard-demo.jpg) |

*Images from the demo video. All company names and numbers are examples.*

## Features

- Reads Arabic and English invoices (images and PDF)
- Reads the Saudi e-invoice QR code (ZATCA TLV) and compares it with the printed totals
- Checks the buyer VAT number, the 15% VAT, the totals and duplicate invoices
- Restricted input VAT (food, hospitality, entertainment) is not counted as recoverable
- Credit notes are subtracted
- Invoice files archived in Google Drive by month, with the link in the sheet
- AI agent that answers questions about invoices, by text or voice message
- Weekly report, quarterly VAT report with Excel, and a reminder before the VAT deadline
- Dashboard page
- Gemini first, Claude as fallback, with retries on every step

## Repository

| Folder | Content |
|---|---|
| `workflows/01-main.json` | Main workflow: Telegram bot, invoice reading, checks, Drive, Sheets, Q&A agent, dashboard |
| `workflows/02-search-tool.json` | Read-only search tool used by the Q&A agent |
| `workflows/03-reports.json` | Weekly report, quarterly VAT report, VAT deadline reminder |
| `workflows/04-legal-pages.json` | Home page and privacy policy (for the Google OAuth consent screen) |
| `qr-decoder/` | Small Python service that finds and decodes QR codes in images and PDFs |

## Setup

1. Import the 4 files in `workflows/` into n8n (Workflows → Import from file).
2. Create the credentials in n8n: Telegram, Google Gemini, Anthropic, Google Service Account (Sheets), Google Drive OAuth2. Then select them in the nodes.
3. Replace the placeholders: `YOUR_GOOGLE_SHEET_ID`, `YOUR_DRIVE_FOLDER_ID`, `your-n8n-domain.com`, and the example Telegram IDs (`111111111`, `222222222`) in the reports workflow.
4. Edit the **Company Settings** node in the main workflow: company name, VAT number, allowed Telegram users.
5. In the **Dashboard** node, replace `CHANGE_ME_DASHBOARD_KEY` with a long random key (and use the same key in **Send Dashboard Link**).
6. Install the QR service on the n8n server: `bash qr-decoder/install_qr.sh`
7. Publish the workflows.

## Security

- No API keys or passwords are stored in this repository. Credentials live only inside n8n.
- Client data was removed: company name, VAT number, sheet and folder IDs and user IDs are examples.
- The QR service runs on the same server as n8n and is not exposed to the internet.

## Tech

n8n · Google Gemini · Anthropic Claude · Google Sheets · Google Drive · Telegram Bot API · Python (OpenCV, pypdfium2) · Docker · Oracle Cloud

---
Built by Obada Sabbah · sobada795@gmail.com
