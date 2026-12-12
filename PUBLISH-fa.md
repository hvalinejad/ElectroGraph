# انتشار ElectroGraph 2.4 در GitHub

این راهنما برای یک مخزن **جدید** و عمومی با نام پیشنهادی `hvalinejad/ElectroGraph` است. اگر مخزنی با همین نام وجود دارد، قبل از هر تغییر آن را بررسی کنید؛ از force push استفاده نکنید.

1. فایل ZIP را در یک پوشه جدید استخراج کنید؛ فایل `.env`، پایگاه داده و داده‌های شخصی نسخه نصب‌شده را به آن منتقل نکنید.
2. Git و GitHub CLI را در صورت نیاز در PowerShell نصب کنید:

```powershell
winget install --id Git.Git -e
winget install --id GitHub.cli -e
```

3. پنجره PowerShell جدید را در پوشه دارای README و compose.yaml باز کنید. در مرورگر وارد حساب خود شوید:

```powershell
gh auth login --hostname github.com --git-protocol https --web
gh auth setup-git
gh api user --jq .login
```

فقط اگر خروجی `hvalinejad` است ادامه دهید. اگر Git هنوز نام و ایمیل ندارد، آن‌ها را با `git config user.name` و `git config user.email` در مخزن محلی تنظیم کنید. برای حفظ حریم خصوصی می‌توانید ایمیل noreply حساب GitHub خود را از تنظیمات همان حساب بردارید.

```powershell
git init -b main
git add .
git status --short
git diff --cached --stat
```

فهرست را بررسی کنید؛ `.env` یا فایل خصوصی نباید در آن باشد. `.env.example` خالی و قابل انتشار است.

```powershell
git commit -m "Release ElectroGraph v2.4.0"
gh repo create hvalinejad/ElectroGraph --public --source=. --remote=origin --push
gh repo view hvalinejad/ElectroGraph --json url,visibility
```

این دستورات یک مخزن عمومی جدید ایجاد می‌کنند و کد را ارسال می‌کنند. در صورت وجود مخزن هم‌نام، ایجاد شکست می‌خورد؛ مخزن موجود را خودکار بازنویسی نکنید. این بسته فاقد مجوز نرم‌افزاری انتخاب‌شده توسط مالک است. قبل از اعطای حقوق استفاده مجدد، مجوز مناسب را تعیین کنید. انتشار عمومی کد به معنای انتشار عمومی سرویس محلی نیست.
