-- Профил: ҳудуди дарозии матнҳо (то касе ба профил мегабайтҳо матн нанависад)
alter table public.profiles
  add constraint profiles_name_len check (name is null or length(name) <= 80),
  add constraint profiles_phone_len check (phone is null or length(phone) <= 30),
  add constraint profiles_city_len check (city is null or length(city) <= 80),
  add constraint profiles_address_len check (address is null or length(address) <= 300),
  add constraint profiles_lang_chk check (language is null or language in ('tg', 'ru', 'en'));
