-- Ship Your Cart v11: lower profit for expensive Aramex zones (zones 6, 7 and 8).
-- These are Egypt, Africa, the Levant (Jordan, Lebanon, Iraq, Syria, Yemen), Iran, Turkey,
-- Latin America, the Caribbean, the Pacific islands and the European countries outside the contract list.
-- Their Aramex cost is high, so they get one flat profit % (default 50%) at every weight,
-- instead of the normal 150% (up to 10 kg) / 100% (above 10 kg).
-- Change the % any time in admin → الأسعار (field "ربح الدول الغالية %").
-- Run once in Supabase → SQL Editor (after v10). Safe to re-run. No data is deleted.

-- 1. The setting
insert into public.settings (key, value) values ('remote_markup_pct', 50)
  on conflict (key) do nothing;

-- 2. Which zones count as "expensive"
create table if not exists public.carrier_remote_zones (
  carrier text not null references public.carriers(id) on delete cascade,
  zone    text not null,
  primary key (carrier, zone)
);
alter table public.carrier_remote_zones enable row level security;
drop policy if exists carrier_remote_zones_admin on public.carrier_remote_zones;
create policy carrier_remote_zones_admin on public.carrier_remote_zones for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

insert into public.carrier_remote_zones (carrier, zone) values
  ('aramex','AD'), ('aramex','AF'), ('aramex','AG'), ('aramex','AI'), ('aramex','AL'), ('aramex','AM'), ('aramex','AO'), ('aramex','AR'), ('aramex','AS'), ('aramex','AT'),
  ('aramex','AW'), ('aramex','AZ'), ('aramex','BB'), ('aramex','BE'), ('aramex','BG'), ('aramex','BI'), ('aramex','BM'), ('aramex','BO'), ('aramex','BR'), ('aramex','BS'),
  ('aramex','BW'), ('aramex','BY'), ('aramex','BZ'), ('aramex','CD'), ('aramex','CF'), ('aramex','CG'), ('aramex','CH'), ('aramex','CI'), ('aramex','CK'), ('aramex','CL'),
  ('aramex','CM'), ('aramex','CO'), ('aramex','CR'), ('aramex','CV'), ('aramex','CW'), ('aramex','CY'), ('aramex','CZ'), ('aramex','DJ'), ('aramex','DK'), ('aramex','DM'),
  ('aramex','DO'), ('aramex','DY'), ('aramex','DZ'), ('aramex','EC'), ('aramex','EE'), ('aramex','EG'), ('aramex','ER'), ('aramex','ET'), ('aramex','FI'), ('aramex','FJ'),
  ('aramex','FK'), ('aramex','FM'), ('aramex','FO'), ('aramex','GA'), ('aramex','GD'), ('aramex','GE'), ('aramex','GF'), ('aramex','GG'), ('aramex','GH'), ('aramex','GI'),
  ('aramex','GL'), ('aramex','GM'), ('aramex','GN'), ('aramex','GP'), ('aramex','GQ'), ('aramex','GR'), ('aramex','GT'), ('aramex','GU'), ('aramex','GW'), ('aramex','GY'),
  ('aramex','HN'), ('aramex','HR'), ('aramex','HT'), ('aramex','HU'), ('aramex','HV'), ('aramex','IC'), ('aramex','IE'), ('aramex','IQ'), ('aramex','IR'), ('aramex','IS'),
  ('aramex','JE'), ('aramex','JM'), ('aramex','JO'), ('aramex','KE'), ('aramex','KG'), ('aramex','KI'), ('aramex','KM'), ('aramex','KN'), ('aramex','KY'), ('aramex','KZ'),
  ('aramex','LB'), ('aramex','LC'), ('aramex','LI'), ('aramex','LK'), ('aramex','LR'), ('aramex','LS'), ('aramex','LT'), ('aramex','LU'), ('aramex','LV'), ('aramex','LY'),
  ('aramex','MA'), ('aramex','MC'), ('aramex','MD'), ('aramex','ME'), ('aramex','MG'), ('aramex','MK'), ('aramex','ML'), ('aramex','MN'), ('aramex','MP'), ('aramex','MQ'),
  ('aramex','MR'), ('aramex','MS'), ('aramex','MT'), ('aramex','MU'), ('aramex','MV'), ('aramex','MW'), ('aramex','MX'), ('aramex','MZ'), ('aramex','NA'), ('aramex','NC'),
  ('aramex','NE'), ('aramex','NG'), ('aramex','NI'), ('aramex','NL'), ('aramex','NO'), ('aramex','NP'), ('aramex','NR'), ('aramex','NU'), ('aramex','PA'), ('aramex','PE'),
  ('aramex','PF'), ('aramex','PG'), ('aramex','PK'), ('aramex','PL'), ('aramex','PR'), ('aramex','PT'), ('aramex','PW'), ('aramex','PY'), ('aramex','RE'), ('aramex','RO'),
  ('aramex','RW'), ('aramex','SB'), ('aramex','SC'), ('aramex','SD'), ('aramex','SE'), ('aramex','SI'), ('aramex','SK'), ('aramex','SL'), ('aramex','SM'), ('aramex','SN'),
  ('aramex','SO'), ('aramex','SR'), ('aramex','SS'), ('aramex','ST'), ('aramex','SU'), ('aramex','SV'), ('aramex','SX'), ('aramex','SY'), ('aramex','SZ'), ('aramex','TC'),
  ('aramex','TD'), ('aramex','TG'), ('aramex','TJ'), ('aramex','TM'), ('aramex','TN'), ('aramex','TO'), ('aramex','TP'), ('aramex','TR'), ('aramex','TT'), ('aramex','TV'),
  ('aramex','TZ'), ('aramex','UA'), ('aramex','UG'), ('aramex','UY'), ('aramex','UZ'), ('aramex','VA'), ('aramex','VC'), ('aramex','VE'), ('aramex','VG'), ('aramex','VI'),
  ('aramex','VU'), ('aramex','WS'), ('aramex','XS'), ('aramex','YE'), ('aramex','YT'), ('aramex','YU'), ('aramex','ZA'), ('aramex','ZM'), ('aramex','ZW')
  on conflict do nothing;

-- 3. Price function: same as v9, plus the flat profit for expensive zones
create or replace function public.price_for(p_carrier text, p_cc text, p_kg numeric)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare c public.carriers; z text; p numeric; ov numeric; om text; top_kg numeric; top_p numeric; mk numeric; hv_kg numeric; hv_mk numeric; rm_mk numeric;
begin
  if p_kg is null or p_kg <= 0 then return null; end if;
  select * into c from public.carriers where id = p_carrier and active;
  if not found or p_kg > c.max_kg then return null; end if;
  select zone into z from public.carrier_zones where carrier = p_carrier and country_code = upper(p_cc);
  if z is null then return null; end if;
  select price into p from public.carrier_rates
   where carrier = p_carrier and zone = z and max_kg >= p_kg order by max_kg limit 1;
  if p is null then
    select per_kg, mode into ov, om from public.carrier_rates_over
     where carrier = p_carrier and zone = z and from_kg < p_kg order by from_kg desc limit 1;
    if ov is null then return null; end if;
    if om = 'add_half' then
      select max_kg, price into top_kg, top_p from public.carrier_rates
       where carrier = p_carrier and zone = z order by max_kg desc limit 1;
      p := top_p + ceil((p_kg - top_kg) / 0.5) * ov;
    else
      p := ceil(p_kg) * ov;
    end if;
  end if;
  -- expensive zones: one flat profit at every weight
  if exists (select 1 from public.carrier_remote_zones where carrier = p_carrier and zone = z) then
    select value into rm_mk from public.settings where key = 'remote_markup_pct';
    if rm_mk is not null then
      return ceil(p * (1 + c.fuel_pct / 100) * (1 + rm_mk / 100));
    end if;
  end if;
  mk := c.markup_pct;
  select value into hv_kg from public.settings where key = 'heavy_from_kg';
  select value into hv_mk from public.settings where key = 'heavy_markup_pct';
  if hv_kg is not null and hv_mk is not null and p_kg > hv_kg and hv_mk < mk then
    -- capped profit, but never cheaper than the price at the threshold weight
    return greatest(ceil(p * (1 + c.fuel_pct / 100) * (1 + hv_mk / 100)), public.price_for(p_carrier, p_cc, hv_kg));
  end if;
  return ceil(p * (1 + c.fuel_pct / 100) * (1 + mk / 100));
end $$;
revoke all on function public.price_for(text, text, numeric) from public, anon, authenticated;

-- 4. Optional: Aramex cannot ship to Sudan or South Sudan right now (confirmed 19 Oct 2026).
--    Remove the two lines' leading "--" to stop the calculator quoting them.
-- delete from public.carrier_zones where carrier = 'aramex' and country_code in ('SD', 'SS');

-- 5. Check: Egypt 1 kg should now be RM 1,247 and UAE 1 kg still RM 121
-- select public.price_for('aramex', 'EG', 1) as egypt_1kg, public.price_for('aramex', 'AE', 1) as uae_1kg;
