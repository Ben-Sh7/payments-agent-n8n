-- n8n connects with this role. It can run the tools, but it cannot change a transaction,
-- edit an article, or touch anything outside this list.
\getenv pw BOT_DB_PASSWORD
CREATE ROLE bot_app LOGIN PASSWORD :'pw';
CREATE SCHEMA memory AUTHORIZATION bot_app;           -- n8n keeps the conversations here
GRANT USAGE ON SCHEMA app TO bot_app;
GRANT SELECT ON ALL TABLES IN SCHEMA app TO bot_app;
GRANT INSERT ON app.refunds, app.tickets, app.tool_calls, app.check_runs, app.check_results TO bot_app;
GRANT UPDATE (decision) ON app.check_runs TO bot_app;
REVOKE EXECUTE ON FUNCTION app.load_help(text) FROM PUBLIC;
