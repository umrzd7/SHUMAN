alter function public.status_label(text) set search_path = public;
-- Trigger functions: never callable through the API (triggers still run).
revoke execute on function public.audit_row(), public.bootstrap_owner(), public.on_message(), public.validate_setting()
  from public, anon, authenticated;
-- Staff/customer-only RPCs: no anonymous access at all.
revoke execute on function public.admin_list_customers(text), public.admin_list_staff(), public.admin_record_payment(bigint, integer),
  public.admin_revoke_role(uuid), public.admin_set_order_status(bigint, text, text), public.admin_set_role(text, text),
  public.admin_set_support_access(uuid, boolean), public.admin_set_suspended(uuid, boolean),
  public.admin_stats(timestamptz, timestamptz), public.chat_inbox(), public.chat_mark_read(bigint),
  public.mark_notifications_read(bigint[])
  from public, anon;
grant execute on function public.admin_list_customers(text), public.admin_list_staff(), public.admin_record_payment(bigint, integer),
  public.admin_revoke_role(uuid), public.admin_set_order_status(bigint, text, text), public.admin_set_role(text, text),
  public.admin_set_support_access(uuid, boolean), public.admin_set_suspended(uuid, boolean),
  public.admin_stats(timestamptz, timestamptz), public.chat_inbox(), public.chat_mark_read(bigint),
  public.mark_notifications_read(bigint[])
  to authenticated;
