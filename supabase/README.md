# TalebGo Supabase setup

This folder contains the first backend schema for TalebGo.

## Create a dedicated project
1. Open https://supabase.com/dashboard
2. Create a new project named **TalebGo** (do not reuse the CashVelo project).
3. Save the database password privately.
4. Wait for the project to finish provisioning.

## Create the database
1. Open **SQL Editor** in the TalebGo project.
2. Open `schema.sql` from this folder.
3. Paste the full contents into a new SQL query and run it.
4. Confirm that the tables `profiles`, `lessons`, `study_tasks`, `exams`, `notes`, and `revisions` exist.

## Send the browser configuration
Open **Project Settings → API** (sometimes shown as **Data API**) and copy:
- Project URL
- Publishable key (or legacy anon key)

Send those two values here so the website can be connected. These are browser-side public configuration values, not the database password or service-role key. Never share the service-role key, database password, or an account password.

## Current schema security
- Student planner data is restricted to its owner with Row Level Security.
- Revision metadata is readable only for published materials matching the student's level and grade.
- Revision storage is private; upload/delete is admin-only.
- New auth users receive a student profile automatically.
- Admins are promoted manually by an authorized project owner in SQL after the account is created.

## Not yet connected
The current GitHub Pages app is still a local browser prototype until the project URL and publishable/anon key are configured and the frontend auth/data layer is wired to Supabase.
