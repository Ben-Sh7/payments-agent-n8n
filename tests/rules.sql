-- The refund policy and the privacy rules, tested directly against the database.
-- Runs in a transaction that is rolled back, so it leaves nothing behind.
\set ON_ERROR_STOP on
BEGIN;
CREATE FUNCTION pg_temp.refund(ref text, email text, scope text DEFAULT 't1') RETURNS text LANGUAGE sql AS
$$ SELECT coalesce(r->>'error', 'ok') FROM app.request_refund('s', 't', scope, ref, email, 'reason') r $$;
CREATE FUNCTION pg_temp.expect(what text, got text, wanted text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF got IS DISTINCT FROM wanted AND got NOT LIKE wanted THEN RAISE EXCEPTION 'FAILED %: got "%", wanted "%"', what, got, wanted; END IF;
  RAISE NOTICE 'ok   %', what;
END $$;
\o /dev/null
SELECT pg_temp.expect('a valid refund is accepted',        pg_temp.refund('DP-1001', 'dana@example.com'), 'ok');
SELECT pg_temp.expect('the same refund twice is refused',  pg_temp.refund('DP-1001', 'dana@example.com'), '%already refunded%');
SELECT pg_temp.expect('another scope is not affected',     pg_temp.refund('DP-1001', 'dana@example.com', 't2'), 'ok');
SELECT pg_temp.expect('case and spaces do not matter',     pg_temp.refund(' dp-1002 ', 'Dana@Example.com'), 'ok');
SELECT pg_temp.expect('too old is refused',                pg_temp.refund('DP-2001', 'omar@example.com'), '%older than 14 days%');
SELECT pg_temp.expect('above the limit is refused',        pg_temp.refund('DP-3001', 'rina@example.com'), '%above 200 USD%');
SELECT pg_temp.expect('a failed deposit is refused',       pg_temp.refund('DP-4001', 'noa@example.com'), '%not completed%');
SELECT pg_temp.expect('refunded in the past is refused',   pg_temp.refund('DP-5001', 'shira@example.com'), '%already refunded%');
SELECT pg_temp.expect('a withdrawal is refused',           pg_temp.refund('WD-7001', 'rina@example.com'), '%only deposits%');
SELECT pg_temp.expect('someone else''s and a missing transaction look the same',
  pg_temp.refund('DP-1001', 'omar@example.com'), pg_temp.refund('DP-9999', 'omar@example.com'));
SELECT pg_temp.expect('missing arguments are refused',     pg_temp.refund(NULL, NULL), 'No transaction matches%');
SELECT pg_temp.expect('SQL in a search is only text',
  app.search_help('s', 't', $q$'; DROP TABLE app.articles; -- & | ! ( <->$q$) IS NOT NULL || '', 'true');
SELECT pg_temp.expect('a search for code P05 finds its section first',
  app.search_help('s', 't', 'declined code P05')->'results'->0->>'section', 'Code P05%');
SELECT pg_temp.expect('an unknown topic returns nothing',
  jsonb_array_length(app.search_help('s', 't', 'seashells')->'results')::text, '0');
SELECT pg_temp.expect('the articles state the same policy as the code',
  (SELECT string_agg(body, ' ' ORDER BY section) FROM app.articles WHERE id = 'refunds'), '%refunded once, up to 14 days%up to 200 USD%');
SELECT pg_temp.expect('an invented number is noticed',
  (SELECT invented_ids::text FROM app.finish_turn('s', 't', 'Your refund is RF-999999')), 'true');
SELECT pg_temp.expect('a real number is accepted',
  (SELECT invented_ids::text FROM app.finish_turn('s', 't', 'Your refund is ' ||
    (SELECT result->>'refund_id' FROM app.tool_calls WHERE session_id = 's' AND result ? 'refund_id' LIMIT 1))), 'false');
SELECT pg_temp.expect('the n8n role cannot change a transaction',
  has_table_privilege('bot_app', 'app.transactions', 'UPDATE')::text, 'false');
SELECT pg_temp.expect('the n8n role cannot read files through the article loader',
  has_function_privilege('bot_app', 'app.load_help(text)', 'EXECUTE')::text, 'false');
ROLLBACK;
