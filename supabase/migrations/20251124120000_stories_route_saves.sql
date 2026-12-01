create table public.stories (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text,
  media_path text,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours',
  constraint stories_content_required check (
    nullif(trim(body), '') is not null or media_path is not null
  )
);

create index stories_active_idx on public.stories (expires_at desc, created_at desc);
alter table public.stories enable row level security;

create policy "aktif hikayeler okunur" on public.stories
  for select to authenticated using (expires_at > now());
create policy "hikaye eklenir" on public.stories
  for insert to authenticated
  with check (
    author_id = auth.uid()
    and expires_at > now()
    and expires_at <= now() + interval '24 hours 5 minutes'
    and (media_path is null or split_part(media_path, '/', 1) = auth.uid()::text)
  );
create policy "kendi hikayesini siler" on public.stories
  for delete to authenticated using (author_id = auth.uid());

create or replace function public.add_direct_conversation_creator()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.kind = 'direct' then
    insert into public.conversation_members (conversation_id, user_id)
    values (new.id, new.created_by)
    on conflict (conversation_id, user_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger on_direct_conversation_created
  after insert on public.conversations
  for each row execute function public.add_direct_conversation_creator();

create table public.route_saves (
  user_id uuid not null references public.profiles (id) on delete cascade,
  route_id uuid not null references public.routes (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, route_id)
);

alter table public.route_saves enable row level security;
create policy "rota kayitlari okunur" on public.route_saves
  for select to authenticated using (user_id = auth.uid());
create policy "herkese acik rota kaydedilir" on public.route_saves
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.routes r
      where r.id = route_id and r.visibility = 'public' and r.deleted_at is null
    )
  );
create policy "rota kaydi silinir" on public.route_saves
  for delete to authenticated using (user_id = auth.uid());

drop policy if exists "waypoint okunur" on public.route_waypoints;
create policy "waypoint rota gorunurlugu" on public.route_waypoints
  for select to authenticated
  using (
    exists (
      select 1 from public.routes r
      where r.id = route_id
        and r.deleted_at is null
        and (r.visibility = 'public' or r.owner_id = auth.uid())
    )
  );

create or replace function public.refresh_poi_rating_summary(p_poi_id uuid)
returns void
language sql
security definer
set search_path = public
as $$
  update public.pois p
  set avg_rating = coalesce(
        (select round(avg(r.score)::numeric, 2)
         from public.poi_reviews r
         where r.poi_id = p_poi_id),
        0
      ),
      rating_count = (
        select count(*)::integer
        from public.poi_reviews r
        where r.poi_id = p_poi_id
      )
  where p.id = p_poi_id;
$$;

create or replace function public.update_poi_rating_summary()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    perform public.refresh_poi_rating_summary(old.poi_id);
    return old;
  end if;
  if tg_op = 'UPDATE' and old.poi_id is distinct from new.poi_id then
    perform public.refresh_poi_rating_summary(old.poi_id);
  end if;
  perform public.refresh_poi_rating_summary(new.poi_id);
  return new;
end;
$$;

create trigger poi_review_rating_summary
  after insert or update or delete on public.poi_reviews
  for each row execute function public.update_poi_rating_summary();
