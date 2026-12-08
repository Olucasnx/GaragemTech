-- Painel admin: valores com abreviação (10K, 5M, 2B, 3T, 4Qa, 5Qi, 6Sx … 999Vg).
--
-- O painel (index.html, parseAmt/ADM_MAX) aceita toda a tabela de sufixos que o jogo exibe
-- (FMT_U: K M B T Qa Qi Sx Sp Oc No Dc Ud Dd Td Qad Qid Sxd Spd Ocd Nod Vg = 10^3 … 10^63).
-- A função admin_send_command tinha um teto fixo de 1e15 (1 Qa), que recusava qualquer valor
-- acima de 4Qa. Este arquivo sobe o teto para 1e66 (999 Vg), igual ao ADM_MAX do cliente.
-- O resto da função é idêntico ao que estava em produção. A coluna admin_commands.amount é
-- numeric e placar.score é double precision, então nenhum tipo estoura com esses valores.
--
-- Aplicado em 2026-12-08 via Supabase (migration "admin_send_command_raise_amount_cap").

create or replace function public.admin_send_command(target uuid, kind text, amount numeric default 0, payload jsonb default '{}'::jsonb)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare pn text; em text;
begin
  if not public.is_admin() then raise exception 'forbidden' using errcode = '42501'; end if;
  if kind not in ('money','diamonds','code','level','trophy') then raise exception 'invalid kind'; end if;
  -- Teto do painel admin: até 999 Vg (10^66). Precisa bater com ADM_MAX no index.html.
  if abs(coalesce(amount,0)) > 1e66 then raise exception 'amount too large'; end if;
  if kind = 'level' and (coalesce((payload->>'level')::int, 0) not between 1 and 1000) then raise exception 'invalid level'; end if;
  if kind = 'trophy' and (payload->>'i') is null then raise exception 'invalid trophy'; end if;
  select name into pn from public.placar where user_id = target;
  select email into em from auth.users where id = auth.uid();
  insert into public.admin_commands(target, kind, amount, payload, created_by)
    values (target, kind, amount, payload, auth.uid());
  insert into public.admin_log(admin_id, admin_email, target, target_name, action, detail)
    values (auth.uid(), em, target, pn, kind, jsonb_build_object('amount', amount, 'payload', payload));
end $function$;
