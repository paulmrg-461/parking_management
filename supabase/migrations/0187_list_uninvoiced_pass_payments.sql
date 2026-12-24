-- Paid pass charges of the active lot that can be invoiced and have no live
-- document, newest first. A parking session is found by plate in the history; a
-- pass payment left the screen once it was collected. Same permission as
-- `issue_fiscal_document`: any member of the lot. It says whether a customer is
-- waiting, never who.
create or replace function public.list_uninvoiced_pass_payments(
    p_limit integer default 50
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    lot integer;
begin
    perform public.require_app_user();
    lot := public.current_lot_id();
    return (
        select coalesce(jsonb_agg(jsonb_build_object(
                   'payment_id', item.id,
                   'plate', item.plate,
                   'amount', item.amount,
                   'paid_at', item.paid_at,
                   'invoice_requested', item.is_requested
               ) order by item.paid_at desc, item.id desc), '[]'::jsonb)
          from (
              select p.id, v.plate, p.amount, p.paid_at,
                     exists (select 1 from public.fiscal_invoice_requests r
                              where r.source_kind = 'pass_payment'
                                and r.source_id = p.id) as is_requested
                from public.monthly_pass_payments p
                join public.fiscal_settings fs on fs.lot_id = p.lot_id and fs.mode <> 'off'
                join public.monthly_passes mp on mp.id = p.monthly_pass_id
                join public.vehicles v on v.id = mp.vehicle_id
               where p.lot_id = lot
                 and p.status = 'paid'
                 and p.amount > 0
                 and p.paid_at >= fs.started_at
                 and not exists (
                     select 1 from public.fiscal_documents d
                      where d.source_kind = 'pass_payment' and d.source_id = p.id
                        and d.doc_type in ('pos', 'invoice')
                        and d.voided_at is null)
               order by p.paid_at desc, p.id desc
               limit least(greatest(coalesce(p_limit, 50), 1), 200)
          ) item
    );
end;
$$;

revoke all on function public.list_uninvoiced_pass_payments(integer) from public, anon;
grant execute on function public.list_uninvoiced_pass_payments(integer) to authenticated;
