-- Comprobantes adjuntos a gastos. Correr una sola vez en el SQL Editor de Supabase.
-- gasto_id va SIN foreign key a propósito: al convertir un gasto (a cuotas o a suscripción)
-- la app lo borra y lo vuelve a crear con el mismo id, y un CASCADE se llevaría los adjuntos.
create table if not exists public.gasto_adjuntos (
  id uuid primary key default gen_random_uuid(),
  gasto_id uuid not null,
  user_id uuid not null default auth.uid(),
  path text not null unique,
  nombre text not null,
  created_at timestamptz not null default now(),
  check (path like user_id::text || '/%')
);
create index if not exists gasto_adjuntos_gasto on public.gasto_adjuntos (gasto_id);
alter table public.gasto_adjuntos enable row level security;

-- Ve el adjunto quien lo subió y quien puede ver el gasto (hereda las políticas de gastos).
create policy "adjuntos_select" on public.gasto_adjuntos for select to authenticated
  using (user_id = auth.uid() or exists (select 1 from public.gastos g where g.id = gasto_id));
create policy "adjuntos_insert" on public.gasto_adjuntos for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from public.gastos g where g.id = gasto_id));
create policy "adjuntos_delete" on public.gasto_adjuntos for delete to authenticated
  using (user_id = auth.uid());

-- Bucket privado, 10 MB por archivo, solo imágenes y PDF.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('comprobantes', 'comprobantes', false, 10485760, array['image/*','application/pdf'])
on conflict (id) do nothing;

create policy "comprobantes_select" on storage.objects for select to authenticated
  using (bucket_id = 'comprobantes' and ((storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.gasto_adjuntos a where a.path = storage.objects.name)));
create policy "comprobantes_insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'comprobantes' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "comprobantes_delete" on storage.objects for delete to authenticated
  using (bucket_id = 'comprobantes' and (storage.foldername(name))[1] = auth.uid()::text);

-- Control: tiene que devolver true. Si devuelve false, avisar antes de subir nada.
select relrowsecurity as gastos_tiene_rls from pg_class where oid = 'public.gastos'::regclass;
