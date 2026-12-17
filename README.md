# TalebGo | طالب جو

A bilingual (Arabic/English) student planner for Egyptian school and university students.

## Live website
After GitHub Pages is enabled, the site is:
https://stevegit22.github.io/TalebGo/

## Current app
- Responsive navy-and-gold interface
- Arabic RTL and English LTR interface
- Light and dark themes
- Student profile setup for primary, preparatory, secondary, and university
- Dashboard, weekly private-lesson timetable, study tasks, homework, exams, and notes
- 25-minute focus timer
- Supabase email/password authentication and per-account cloud data
- Row Level Security policies in `supabase/schema.sql`

## Backend setup

TalebGo uses its own Supabase project. Do not use the separate CashVelo project.

1. Open the TalebGo Supabase project.
2. Open **SQL Editor**.
3. Run the complete contents of `supabase/schema.sql`.
4. In **Authentication → URL Configuration**, add the GitHub Pages URL to the allowed redirect/site URLs.
5. In **Authentication → Providers → Email**, choose whether email confirmation is required. If confirmation is enabled, new users must confirm their email before signing in.

The browser uses the Supabase publishable key. Never put a service-role key or database password in this repository.

## Not finished yet
- Revision PDFs are not yet listed or downloadable in the app.
- Admin upload and publishing screens are not yet connected.
- Profile editing and the full grade-specific curriculum choices still need refinement.
- Android APK packaging and end-to-end testing remain.

## Revision storage plan
PDF files will use the private `talebgo-revisions` Supabase Storage bucket created by the SQL schema. The `revisions` table stores each file's grade, subject, term, type, and storage path. Students should only see published materials matching their own education level and grade.

## Development checklist
1. Apply and verify the database schema.
2. Test signup, email confirmation (if enabled), login, logout, and account isolation.
3. Test create, edit, delete, and sync for lessons, tasks, exams, and notes.
4. Build the admin-only revision upload/publish workflow.
5. Build student revision filtering and secure downloads.
6. Test Arabic, mobile layout, and theme switching.
7. Enable/verify GitHub Pages and test the live URL.
8. Package and test the Android APK.

## Enable GitHub Pages
In repository **Settings → Pages**, choose **Deploy from a branch**, select **main** and **/(root)**, then save.
