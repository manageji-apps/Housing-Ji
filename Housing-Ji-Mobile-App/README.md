# Housing-Ji - Housing Society Management System (Android (Flutter))

Offline-first app generated from the Ji kit (the Church-Ji / Ministry-Ji code base): every device keeps its own SQLite database; the
organisation's central copy is a Google Sheet reached through an Apps Script web app. No other server.

## Login (same as Church-Ji)
1. Admin installs the app, chooses **I am the admin**, enters mobile number, name, organisation name and the Google Sheet web-app URL
   (in-app setup guide; `assets/*_apps_script.txt` is the script to paste) -> organisation created, **invite code** shown under Users.
2. A team member chooses **I am a user**, enters mobile number, name and the invite code -> **Request access**.
3. The admin opens **Users**, approves the device and gives roles. One-time: afterwards the app opens straight in.
4. The admin can disable a person, log every device out, and recover the organisation on a new device with the admin key.

## Modules
* Flats and plots and members with status
* Automatic bill schedule with yearly increase; late fee on late payment
* Receipts, waivers (manager only), arrears report
* Deposit held, adjusted and refunded
* Complaints and requests with priority and assignment
* Expenses and documents with expiry alerts
* Share certificate, nominee and transfer history
* General body / committee meetings and minutes (minutes required before Held)
* Dashboard, reports with Excel / PDF / CSV export
* Users and roles, sync with conflict detection, encrypted backup, audit log

Roles: Organisation Admin, Secretary, Treasurer, Committee Member, Auditor, Member. The matrix lives in `lib/core/perms.dart` and is enforced again by `google-apps-script/Code.gs`.

## Develop
```
flutter pub get
flutter test                       # screens, forms, reports, alerts
node google-apps-script/test.js    # backend: roles, scope, approvals, conflicts
```
Changing `google-apps-script/Code.gs`? Copy it to `assets/*_apps_script.txt` too.
