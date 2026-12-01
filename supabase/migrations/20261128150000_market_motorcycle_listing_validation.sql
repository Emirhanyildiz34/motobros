alter table public.listings
  add constraint listings_year_range_check
  check (year is null or year between 1885 and 2100);

alter table public.listings
  add constraint listings_odometer_nonnegative_check
  check (odometer_km is null or odometer_km >= 0);

create index listings_motorcycle_filter_idx
  on public.listings (brand_id, model_id, price_amount)
  where status = 'active' and deleted_at is null and brand_id is not null;

create or replace function public.validate_motorcycle_listing()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  category_slug text;
  model_brand_id uuid;
begin
  select slug into category_slug
  from public.listing_categories
  where id = new.category_id;

  if category_slug = 'motorcycle' then
    if new.brand_id is null or new.model_id is null then
      raise exception 'Motorcycle listings require a brand and model';
    end if;

    select brand_id into model_brand_id
    from public.motorcycle_models
    where id = new.model_id;

    if model_brand_id is distinct from new.brand_id then
      raise exception 'The selected model does not belong to the selected brand';
    end if;
  end if;

  return new;
end;
$$;

create trigger listings_validate_motorcycle
before insert or update of category_id, brand_id, model_id
on public.listings
for each row
execute function public.validate_motorcycle_listing();
