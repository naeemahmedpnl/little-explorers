-- Little Explorers — development seed data
-- Mirrors flutter/assets/learning_content so local sync works end to end.

insert into public.learning_worlds (id, sort_order, is_published) values
  ('alphabet_forest',   1, true),
  ('number_city',       2, true),
  ('discovery_galaxy',  3, false),
  ('creativity_island', 4, false);

insert into public.learning_modules (id, world_id, skill_category, sort_order, unlock_after) values
  ('letter_explorer',    'alphabet_forest', 'letter_recognition', 1, null),
  ('phonics_garden',     'alphabet_forest', 'phonics',            2, 'letter_explorer'),
  ('trace_write',        'alphabet_forest', 'handwriting',        3, 'letter_explorer'),
  ('story_corner',       'alphabet_forest', 'reading',            4, 'phonics_garden'),
  ('counting_market',    'number_city',     'counting',           1, null),
  ('addition_adventure', 'number_city',     'addition',           2, 'counting_market'),
  ('subtraction_island', 'number_city',     'subtraction',        3, 'addition_adventure'),
  ('shape_factory',      'number_city',     'shapes',             4, 'subtraction_island');

insert into public.activities
  (id, module_id, activity_type, difficulty, min_age_band, max_age_band, est_seconds, is_published) values
  ('alphabet_letters_001', 'letter_explorer',    'choose_symbol',    1, '4-5', '6-7', 180, true),
  ('phonics_sounds_001',   'phonics_garden',     'phonics_picture',  1, '4-5', '6-7', 180, true),
  ('trace_letters_001',    'trace_write',        'trace_letter',     1, '4-5', '6-7', 240, true),
  ('number_counting_001',  'counting_market',    'count_objects',    1, '4-5', '5-6', 180, true),
  ('number_addition_001',  'addition_adventure', 'add_objects',      2, '5-6', '7-8', 180, true),
  ('number_subtract_001',  'subtraction_island', 'subtract_objects', 2, '5-6', '7-8', 180, true);

insert into public.activity_translations (activity_id, locale, title, instruction, reviewed_by_native_speaker) values
  ('alphabet_letters_001', 'en-US', 'Letter Explorer',    'Find the letter',            false),
  ('alphabet_letters_001', 'en-GB', 'Letter Explorer',    'Find the letter',            false),
  ('alphabet_letters_001', 'de-DE', 'Buchstaben-Forscher', 'Finde den Buchstaben',      false),
  ('alphabet_letters_001', 'ur-PK', 'حروف کی پہچان',       'حرف تلاش کریں',              false),
  ('number_counting_001',  'en-US', 'Counting Market',    'How many are there?',        false),
  ('number_counting_001',  'ur-PK', 'گنتی بازار',          'کتنے ہیں؟',                   false),
  ('number_addition_001',  'en-US', 'Addition Adventure', 'How many in all?',           false),
  ('number_subtract_001',  'en-US', 'Subtraction Island', 'How many are left?',         false);

insert into public.achievements (id, achievement_type, rule) values
  ('first_star',      'milestone', '{"stars_total": 1}'),
  ('letter_explorer', 'module',    '{"module": "letter_explorer", "min_stars": 2}'),
  ('counting_star',   'module',    '{"module": "counting_market", "min_stars": 2}');

insert into public.content_packs (id, locale, version, download_size, storage_path, sha256, is_published) values
  ('en-US-core', 'en-US', 1, 96468992, 'en-US/content-v1.json', 'REPLACE_WITH_SHA256', true),
  ('ur-PK-core', 'ur-PK', 1, 67108864, 'ur-PK/content-v1.json', 'REPLACE_WITH_SHA256', true),
  ('de-DE-core', 'de-DE', 1, 73400320, 'de-DE/content-v1.json', 'REPLACE_WITH_SHA256', true);
