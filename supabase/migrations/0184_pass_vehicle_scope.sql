-- Security: a monthly pass cannot pull another lot's vehicle into scope.
--
-- A pass in a lot puts its vehicle in that lot's scope
-- (`vehicle_in_current_lot`), and `passes_admin_write` (0024) only checked the
-- lot of the pass. So a lot admin could insert a pass with a sequential
-- vehicle_id the lot never saw (or re-point one of its passes), read the owner
-- name, phone and notes another lot registered, and delete the pass.
--
-- The new row must now point at a vehicle the writer can already read. The
-- subquery runs as the caller, so `vehicles_read` decides: a visit, an earlier
-- pass or a reservation in this lot, or a platform admin. An out-of-scope id
-- and an id that does not exist fail alike, before the foreign key is checked.
--
-- What keeps working:
--   * the app's sale: its picker lists exactly what `vehicles_read` returns;
--   * editing, renewing by hand and deleting a pass: the pass itself keeps its
--     vehicle in scope;
--   * `renew_monthly_passes` and `settle_pass_renewal`: SECURITY DEFINER, they
--     copy the vehicle of an existing pass.

drop policy if exists passes_admin_write on public.monthly_passes;
create policy passes_admin_write on public.monthly_passes
    for all to authenticated
    using (lot_id = public.current_lot_id() and public.is_lot_admin(lot_id))
    with check (
        lot_id = public.current_lot_id()
        and public.is_lot_admin(lot_id)
        and exists (
            select 1 from public.vehicles v where v.id = monthly_passes.vehicle_id
        )
    );
