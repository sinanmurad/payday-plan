-- Yalnızca günlük istek sayısı, en çok 31 gün. Kişi: Apple işlem numarasının özeti.
create table public.turns (
  day date not null default current_date,
  who text not null,
  n integer not null default 0,
  primary key (day, who)
);
alter table public.turns enable row level security;
revoke all on public.turns from anon, authenticated;

create function public.take_turn(p_who text, p_mine integer, p_month integer, p_all integer)
returns text
language plpgsql
security invoker
set search_path = ''
as $$
declare mine integer;
begin
  delete from public.turns where day < current_date - 30;
  if (select coalesce(sum(n), 0) from public.turns where day = current_date) >= p_all then
    return 'all';
  end if;
  if (select coalesce(sum(n), 0) from public.turns
      where who = p_who and day > current_date - 30) >= p_month then
    return 'month';
  end if;
  insert into public.turns as t (who, n) values (p_who, 1)
    on conflict (day, who) do update set n = t.n + 1
    where t.n < p_mine
    returning n into mine;
  return case when mine is null then 'day' else 'ok' end;
end $$;
revoke execute on function public.take_turn(text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.take_turn(text, integer, integer, integer) to service_role;
grant select, insert, update, delete on public.turns to service_role;
