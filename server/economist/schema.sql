-- Yalnızca günlük istek sayısı. Kişi: Apple işlem numarasının özeti.
create table public.turns (
  day date not null default current_date,
  who text not null,
  n integer not null default 0,
  primary key (day, who)
);
alter table public.turns enable row level security;
revoke all on public.turns from anon, authenticated;

create function public.take_turn(p_who text, p_mine integer, p_all integer)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare mine integer;
begin
  delete from public.turns where day < current_date - 2;
  if (select coalesce(sum(n), 0) from public.turns where day = current_date) >= p_all then
    return false;
  end if;
  insert into public.turns as t (who, n) values (p_who, 1)
    on conflict (day, who) do update set n = t.n + 1
    where t.n < p_mine
    returning n into mine;
  return mine is not null;
end $$;
revoke execute on function public.take_turn(text, integer, integer) from public, anon, authenticated;
grant execute on function public.take_turn(text, integer, integer) to service_role;
grant select, insert, update, delete on public.turns to service_role;
