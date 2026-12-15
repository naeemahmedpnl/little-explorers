-- Little Explorers — picture-choice activities
--
-- Creativity Island (colours, shapes, patterns) and Discovery Galaxy
-- (animals, weather, body) use one new activity type: the child picks a
-- picture (an emoji, a paint colour or a shape).

alter type public.activity_type add value if not exists 'picture_choice';
