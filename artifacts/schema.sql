-- Схема данных для Bunny-points (Supabase / PostgreSQL)
-- Запускать целиком одной транзакцией (при ошибке всё откатывается).

begin;

create table if not exists public.pairs (
    id uuid primary key default gen_random_uuid(),
    pair_code text not null unique,
    created_at timestamptz not null default now()
);

create table if not exists public.profiles (
    id uuid primary key default gen_random_uuid(),
    pair_id uuid not null references public.pairs(id) on delete cascade,
    role_label text not null check (role_label in ('妻', '夫')),
    points integer not null default 0,
    created_at timestamptz not null default now(),
    unique (pair_id, role_label)
);

create table if not exists public.point_events (
    id uuid primary key default gen_random_uuid(),
    pair_id uuid not null references public.pairs(id) on delete cascade,
    actor_profile_id uuid not null references public.profiles(id) on delete cascade,
    target_profile_id uuid not null references public.profiles(id) on delete cascade,
    delta integer not null check (delta in (-100, -50, -10, -1, 1, 10, 50, 100)),
    created_at timestamptz not null default now(),
    check (actor_profile_id <> target_profile_id)
);

create or replace function public.apply_bunny_points(
    p_pair_id uuid,
    p_actor_id uuid,
    p_target_id uuid,
    p_delta integer
)
returns integer
language plpgsql
security definer
as $$
declare
    v_new_points integer;
begin
    if p_actor_id = p_target_id then
        raise exception 'actor and target must be different profiles';
    end if;

    if p_delta not in (-100, -50, -10, -1, 1, 10, 50, 100) then
        raise exception 'invalid delta: %', p_delta;
    end if;

    if not exists (
        select 1 from public.profiles
        where id = p_actor_id and pair_id = p_pair_id
    ) then
        raise exception 'actor profile not found in pair';
    end if;

    update public.profiles
    set points = points + p_delta
    where id = p_target_id and pair_id = p_pair_id
    returning points into v_new_points;

    if not found then
        raise exception 'target profile not found in pair';
    end if;

    insert into public.point_events (pair_id, actor_profile_id, target_profile_id, delta)
    values (p_pair_id, p_actor_id, p_target_id, p_delta);

    return v_new_points;
end;
$$;

commit;