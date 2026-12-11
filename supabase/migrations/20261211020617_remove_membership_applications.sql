-- Membership join / renew / approval removed from the app (2026-12-11).
-- Rows were exported to backups/membership_applications_2026-12-11.json first.
drop function if exists public.approve_application(uuid, text);
drop table if exists public.membership_applications;
drop type if exists public.application_status;
drop type if exists public.application_kind;
