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
    C --> AG["💡 Smart assistant<br/>answers any question<br/>Claude + search tool"]
    AG --> S
    S --> W["🗓️ Reports workflow<br/>weekly · quarterly VAT (Excel)<br/>deadline reminder"]
    S --> DB["📈 Dashboard page"]
```

## Screenshots

| Employee sends an invoice | Ask any question in Arabic | Expenses dashboard |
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
- Smart assistant that answers any question, by text or voice message: invoice questions from the real data ("How much did we pay this supplier?"), and general questions such as VAT rules, Excel or writing a message
- Weekly report, quarterly VAT report with Excel, and a reminder before the VAT deadline
- Dashboard page
- Gemini first, Claude as fallback, with retries on every step

## Results (delivered to a real Saudi company)

Completed project (December 2026), delivered to a Saudi HVAC company. Results from the first 2 weeks of real use:

| | |
|---|---|
| Real invoices recorded | **25** |
| Different suppliers | **21** |
| Invoice types | Arabic and English, photos and PDF, multi-page |
| Time per invoice (photo → saved row + reply) | **about 25 seconds**, instead of about 3 minutes by hand |
| Credit notes handled automatically | 1 (subtracted from expenses and VAT) |
| Invoices flagged for review | 1 (the VAT on the invoice was not 15%, a real problem on the invoice) |

Client amounts are not shown on purpose.

## Challenges and how I solved them

**1. The AI reversed invoice numbers in Arabic invoices.**
Arabic is written right to left, but invoice numbers and VAT numbers are written left to right. The model sometimes returned `2026/0045-INV` instead of `INV-2026/0045`.
→ I rewrote the prompt with strict rules and examples ("copy character by character, never reverse the parts around `-` or `/`"), and added a VAT number check (15 digits, starts and ends with 3) that sends wrong reads to a second, stronger model.

**2. One AI provider is a single point of failure.**
When Gemini was slow or down, invoices were lost.
→ Gemini reads first (fast and cheap). If it fails, the same file goes to Claude automatically. A cheap model is tried first, and a stronger model on the retry. Every network step has retries.

**3. An underscore broke the bot's replies.**
An invoice number like `11_13088` made Telegram reject the message, because `_` means italic in Markdown.
→ All replies now use HTML mode, and every value is escaped (`&`, `<`, `>`).

**4. The Drive archive created a new month folder for every invoice.**
The search step returned "Forbidden", so the workflow thought the folder did not exist.
→ I replaced it with a direct call to the Google Drive API that searches by exact name. If the search fails for any reason, the file goes to the main archive folder, so it never creates duplicate folders.

**5. The AI can misread a number. How do we know?**
→ Saudi e-invoices have a QR code with the seller name, VAT number, total and VAT (ZATCA TLV format). I built a small Python service that finds the QR in photos and PDFs and decodes it. If the printed totals do not match the QR, the invoice goes to review. The QR is also used to fill a missing vendor name.

**6. Not all VAT can be recovered.**
Saudi VAT rules restrict the input VAT on food, hospitality and entertainment.
→ These invoices are still recorded, but their VAT is not counted as recoverable, and the employee gets a note.

**7. Many employees, many questions.**
Managers kept asking "how much did we pay supplier X?".
→ A smart assistant (Claude) with a read-only search tool. The tool does the filtering in code (Arabic text normalization, dates, totals), so the model gets a small answer instead of the whole sheet. This keeps each question at about 5k tokens. Invoice answers come only from the tool results; any other question (VAT rules, Excel, writing a message) is answered from general knowledge. It never guesses that an unknown name is one of the suppliers. Employees can also ask by voice message.

**8. The assistant stopped answering after a few questions.**
The model "thinks" before it answers, and each thinking block is tied to the full conversation before it. The chat memory kept only the last few messages, so older messages were cut, the history no longer matched, and the API rejected every request.
→ The model does not allow turning thinking off, so I fixed the memory instead: a larger window and a new conversation for each employee every day. The history is never cut in the middle of a conversation.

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
