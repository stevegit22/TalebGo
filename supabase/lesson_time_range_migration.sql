-- Run this once in Supabase SQL Editor to support lesson start and end times.
alter table public.lessons
  add column if not exists lesson_end_time time;
