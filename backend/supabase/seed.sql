-- Little Explorers — development seed data
-- Mirrors flutter/assets/learning_content so local sync works end to end.

insert into public.learning_worlds (id, sort_order, is_published) values
  ('alphabet_forest',   1, true),
  ('number_city',       2, true),
  ('discovery_galaxy',  3, true),
  ('creativity_island', 4, true);

insert into public.learning_modules (id, world_id, skill_category, sort_order, unlock_after) values
  ('letter_explorer',    'alphabet_forest', 'letter_recognition', 1, null),
  ('phonics_garden',     'alphabet_forest', 'phonics',            2, 'letter_explorer'),
  ('trace_write',        'alphabet_forest', 'handwriting',        3, 'letter_explorer'),
  ('story_corner',       'alphabet_forest', 'reading',            4, 'phonics_garden'),
  ('counting_market',    'number_city',     'counting',           1, null),
  ('number_hunt',        'number_city',     'number_recognition', 2, 'counting_market'),
  ('addition_adventure', 'number_city',     'addition',           3, 'number_hunt'),
  ('subtraction_island', 'number_city',     'subtraction',        4, 'addition_adventure'),
  ('animal_friends',     'discovery_galaxy',  'animals',          1, null),
  ('weather_watch',      'discovery_galaxy',  'weather',          2, 'animal_friends'),
  ('my_body',            'discovery_galaxy',  'body',             3, 'weather_watch'),
  ('colour_splash',      'creativity_island', 'colors',           1, null),
  ('shape_factory',      'creativity_island', 'shapes',           2, 'colour_splash'),
  ('pattern_path',       'creativity_island', 'patterns',         3, 'shape_factory');

insert into public.activities
  (id, module_id, activity_type, difficulty, min_age_band, max_age_band, est_seconds, is_published) values
  ('alphabet_letters_001', 'letter_explorer',    'choose_symbol',    1, '4-5', '6-7', 180, true),
  ('alphabet_letters_002', 'letter_explorer',    'choose_symbol',    1, '4-5', '6-7', 180, true),
  ('alphabet_letters_003', 'letter_explorer',    'choose_symbol',    2, '4-5', '6-7', 180, true),
  ('alphabet_letters_004', 'letter_explorer',    'choose_symbol',    2, '4-5', '6-7', 180, true),
  ('alphabet_letters_005', 'letter_explorer',    'choose_symbol',    2, '4-5', '6-7', 180, true),
  ('phonics_sounds_001',   'phonics_garden',     'phonics_picture',  1, '4-5', '6-7', 180, true),
  ('phonics_sounds_002',   'phonics_garden',     'phonics_picture',  1, '4-5', '6-7', 180, true),
  ('phonics_sounds_003',   'phonics_garden',     'phonics_picture',  2, '4-5', '6-7', 180, true),
  ('phonics_sounds_004',   'phonics_garden',     'phonics_picture',  2, '4-5', '6-7', 180, true),
  ('phonics_sounds_005',   'phonics_garden',     'phonics_picture',  2, '4-5', '6-7', 180, true),
  ('trace_letters_001',    'trace_write',        'trace_letter',     1, '4-5', '6-7', 240, true),
  ('trace_letters_002',    'trace_write',        'trace_letter',     1, '4-5', '6-7', 240, true),
  ('trace_letters_003',    'trace_write',        'trace_letter',     2, '4-5', '6-7', 240, true),
  ('trace_letters_004',    'trace_write',        'trace_letter',     2, '4-5', '6-7', 240, true),
  ('trace_letters_005',    'trace_write',        'trace_letter',     2, '4-5', '6-7', 240, true),
  ('number_counting_001',  'counting_market',    'count_objects',    1, '4-5', '5-6', 180, true),
  ('number_counting_002',  'counting_market',    'count_objects',    1, '4-5', '5-6', 180, true),
  ('number_counting_003',  'counting_market',    'count_objects',    2, '4-5', '5-6', 180, true),
  ('number_counting_004',  'counting_market',    'count_objects',    2, '4-5', '5-6', 180, true),
  ('number_find_001',      'number_hunt',        'choose_symbol',    1, '4-5', '6-7', 180, true),
  ('number_find_002',      'number_hunt',        'choose_symbol',    2, '4-5', '6-7', 180, true),
  ('number_addition_001',  'addition_adventure', 'add_objects',      2, '5-6', '7-8', 180, true),
  ('number_addition_002',  'addition_adventure', 'add_objects',      2, '5-6', '7-8', 180, true),
  ('number_addition_003',  'addition_adventure', 'add_objects',      3, '5-6', '7-8', 180, true),
  ('number_subtract_001',  'subtraction_island', 'subtract_objects', 2, '5-6', '7-8', 180, true),
  ('number_subtract_002',  'subtraction_island', 'subtract_objects', 2, '5-6', '7-8', 180, true),
  ('number_subtract_003',  'subtraction_island', 'subtract_objects', 3, '5-6', '7-8', 180, true),
  ('animals_001',          'animal_friends',     'picture_choice',   1, '4-5', '6-7', 150, true),
  ('animals_002',          'animal_friends',     'picture_choice',   2, '4-5', '6-7', 150, true),
  ('weather_001',          'weather_watch',      'picture_choice',   1, '4-5', '6-7', 150, true),
  ('weather_002',          'weather_watch',      'picture_choice',   1, '4-5', '6-7', 150, true),
  ('body_001',             'my_body',            'picture_choice',   1, '4-5', '6-7', 150, true),
  ('body_002',             'my_body',            'picture_choice',   2, '4-5', '6-7', 150, true),
  ('colors_001',           'colour_splash',      'picture_choice',   1, '4-5', '6-7', 150, true),
  ('colors_002',           'colour_splash',      'picture_choice',   1, '4-5', '6-7', 150, true),
  ('colors_003',           'colour_splash',      'picture_choice',   2, '4-5', '6-7', 150, true),
  ('shapes_001',           'shape_factory',      'picture_choice',   1, '4-5', '6-7', 150, true),
  ('shapes_002',           'shape_factory',      'picture_choice',   2, '4-5', '6-7', 150, true),
  ('patterns_001',         'pattern_path',       'picture_choice',   1, '4-5', '6-7', 150, true),
  ('patterns_002',         'pattern_path',       'picture_choice',   2, '4-5', '6-7', 150, true);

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
