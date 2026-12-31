-- Loads help/*.md into app.articles, one row per "## " section.
-- Safe to run again after editing an article (the command is in the README).
CREATE FUNCTION app.load_help(p_dir text) RETURNS int LANGUAGE plpgsql AS $$
DECLARE v_file text; v_parts text[]; v_count int := 0;
BEGIN
  DELETE FROM app.articles;
  FOR v_file IN SELECT f FROM pg_ls_dir(p_dir) AS f WHERE f LIKE '%.md' ORDER BY f LOOP
    v_parts := regexp_split_to_array(replace(pg_read_file(p_dir || '/' || v_file), E'\r', ''), E'\n## ');
    INSERT INTO app.articles (id, section, title, heading, body)
    SELECT replace(v_file, '.md', ''), n - 1, trim(substr(split_part(v_parts[1], E'\n', 1), 3)),
           split_part(part, E'\n', 1), trim(substr(part, strpos(part, E'\n') + 1), E'\n')
    FROM unnest(v_parts) WITH ORDINALITY AS s(part, n) WHERE n > 1;
  END LOOP;
  SELECT count(*) INTO v_count FROM app.articles;
  IF v_count = 0 THEN RAISE EXCEPTION 'No help articles found in %', p_dir; END IF;
  RETURN v_count;
END $$;

SELECT app.load_help('/help');
