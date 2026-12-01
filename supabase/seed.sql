-- Katalog tohumu. Kullanıcı içeriği yok.

insert into public.motorcycle_brands (name, slug, country) values
  ('Honda', 'honda', 'JP'),
  ('Yamaha', 'yamaha', 'JP'),
  ('Kawasaki', 'kawasaki', 'JP'),
  ('Suzuki', 'suzuki', 'JP'),
  ('BMW', 'bmw', 'DE'),
  ('KTM', 'ktm', 'AT'),
  ('Ducati', 'ducati', 'IT'),
  ('Triumph', 'triumph', 'GB'),
  ('Harley-Davidson', 'harley-davidson', 'US'),
  ('Royal Enfield', 'royal-enfield', 'IN'),
  ('CFMoto', 'cfmoto', 'CN'),
  ('Bajaj', 'bajaj', 'IN'),
  ('Mondial', 'mondial', 'TR'),
  ('RKS', 'rks', 'TR');

insert into public.motorcycle_models (brand_id, name, slug, category, displacement_cc, year_from)
select b.id, m.name, m.slug, m.category::public.bike_category, m.cc, m.year_from
from public.motorcycle_brands b
join (
  values
    ('honda', 'CB650R', 'cb650r', 'naked', 649, 2019),
    ('honda', 'Africa Twin', 'africa-twin', 'adventure', 1084, 2020),
    ('honda', 'CBR650R', 'cbr650r', 'sport', 649, 2019),
    ('yamaha', 'MT-07', 'mt-07', 'naked', 689, 2018),
    ('yamaha', 'MT-09', 'mt-09', 'naked', 890, 2021),
    ('yamaha', 'Tenere 700', 'tenere-700', 'adventure', 689, 2019),
    ('kawasaki', 'Z650', 'z650', 'naked', 649, 2017),
    ('kawasaki', 'Ninja 400', 'ninja-400', 'sport', 399, 2018),
    ('kawasaki', 'Versys 650', 'versys-650', 'adventure', 649, 2015),
    ('suzuki', 'SV650', 'sv650', 'naked', 645, 2017),
    ('suzuki', 'V-Strom 650', 'v-strom-650', 'adventure', 645, 2017),
    ('bmw', 'R 1250 GS', 'r1250gs', 'adventure', 1254, 2019),
    ('bmw', 'F 900 R', 'f900r', 'naked', 895, 2020),
    ('ktm', '390 Duke', '390-duke', 'naked', 373, 2017),
    ('ktm', '890 Adventure', '890-adventure', 'adventure', 889, 2021),
    ('ducati', 'Monster', 'monster', 'naked', 937, 2021),
    ('cfmoto', '700CL-X', '700cl-x', 'naked', 693, 2022),
    ('mondial', 'HPS 125', 'hps-125', 'naked', 125, 2020),
    ('rks', 'RN 150', 'rn-150', 'naked', 150, 2021)
) as m(brand_slug, name, slug, category, cc, year_from)
  on b.slug = m.brand_slug;

insert into public.listing_categories (slug, name) values
  ('motorcycle', 'Motosiklet'),
  ('helmet', 'Kask'),
  ('jacket', 'Mont'),
  ('gloves', 'Eldiven'),
  ('intercom', 'Interkom'),
  ('spare', 'Yedek parça'),
  ('other', 'Diğer');

insert into public.poi_categories (slug, name, icon_key) values
  ('cafe', 'Motorcu kafe', 'cafe'),
  ('restaurant', 'Yeme içme', 'restaurant'),
  ('viewpoint', 'Manzara', 'viewpoint'),
  ('twisty', 'Virajlı güzergah', 'twisty'),
  ('camp', 'Kamp', 'camp'),
  ('beach', 'Koy / plaj', 'beach'),
  ('fuel', 'Yakıt', 'fuel'),
  ('mechanic', 'Tamirci', 'mechanic');

insert into public.badges (slug, name, description, criteria) values
  ('first-ride', 'İlk tur', 'İlk tamamlanan sürüş', 'ride_count >= 1'),
  ('wingman', 'Artçı', 'Bir sürüşe artçı olarak katıldı', 'joined_as_wingman'),
  ('lead', 'Önde giden', 'Canlı bir sürüşe liderlik etti', 'led_a_ride'),
  ('verified-seller', 'Güvenilir satıcı', 'İlk başarılı ilan satışı', 'sold_listing'),
  ('trail-mapper', 'İz bırakan', 'İlk public rota paylaşımı', 'shared_route');
