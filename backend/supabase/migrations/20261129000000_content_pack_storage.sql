-- Public, read-only bucket for lesson packs (content-packs/<locale>/content-v<N>.json).
-- Packs contain no personal data. Only the service role (content pipeline)
-- can write; apps download over the public URL and verify the sha256 from
-- public.content_packs before installing.
insert into storage.buckets (id, name, public)
values ('content-packs', 'content-packs', true)
on conflict (id) do nothing;
