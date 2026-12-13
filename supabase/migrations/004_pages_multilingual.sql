alter table public.pages add column if not exists title_ru text not null default '';
alter table public.pages add column if not exists body_ru text not null default '';
alter table public.pages add column if not exists title_en text not null default '';
alter table public.pages add column if not exists body_en text not null default '';
update public.pages set
  title_ru = 'Условия доставки',
  body_ru = 'Стоимость доставки зависит от города и показывается при оформлении заказа. Менеджер согласует с вами время доставки.',
  title_en = 'Delivery policy',
  body_en = 'The delivery fee depends on your city and is shown at checkout. Our manager will confirm the delivery time with you.'
where slug = 'delivery' and title_ru = '';
update public.pages set
  title_ru = 'Политика конфиденциальности',
  body_ru = 'Мы используем ваши персональные данные (имя, телефон, адрес, e-mail) только для выполнения заказа и связи с вами и не передаём их третьим лицам, кроме службы доставки для вручения заказа. Чтобы удалить аккаунт и данные, отправьте запрос в разделе «Профиль».',
  title_en = 'Privacy policy',
  body_en = 'We use your personal data (name, phone, address, email) only to fulfil your order and contact you, and never share it with third parties except the delivery service that hands over your order. To delete your account and data, send a request from the Profile section.'
where slug = 'privacy' and title_ru = '';
update public.pages set
  title_ru = 'Обмен и возврат',
  body_ru = 'Товар можно обменять или вернуть в течение 14 дней, если он не был в носке и сохранены бирки. Для этого свяжитесь с нами.',
  title_en = 'Exchanges & returns',
  body_en = 'Items can be exchanged or returned within 14 days if unworn and with tags attached. Just contact us.'
where slug = 'returns' and title_ru = '';
update public.pages set
  title_ru = 'Условия использования',
  body_ru = 'Цены указаны в сомони (TJS). Заказ выполняется после подтверждения менеджером. Оплата производится наличными при получении.',
  title_en = 'Terms of use',
  body_en = 'Prices are shown in somoni (TJS). Orders are processed after confirmation by our manager. Payment is made in cash on delivery.'
where slug = 'terms' and title_ru = '';
