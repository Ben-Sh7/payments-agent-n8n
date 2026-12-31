-- Business data and business rules for the Quill Pay demo. Everything here is fictional.
-- The rules live in these functions, not in the prompt: a confused or manipulated model
-- can call them, but it cannot get around them.

CREATE SCHEMA app;

CREATE TABLE app.transactions (
  reference      text PRIMARY KEY,
  customer_email text        NOT NULL,
  kind           text        NOT NULL CHECK (kind IN ('deposit', 'withdrawal')),
  method         text        NOT NULL,
  amount_usd     numeric(10,2) NOT NULL CHECK (amount_usd > 0),
  status         text        NOT NULL CHECK (status IN ('completed', 'pending', 'failed')),
  reason_code    text,
  days_ago       int         NOT NULL,          -- relative, so the demo never goes stale
  refunded       boolean     NOT NULL DEFAULT false
);

CREATE TABLE app.articles (
  id      text NOT NULL,                        -- file name
  section int  NOT NULL,
  title   text NOT NULL,
  heading text NOT NULL,
  body    text NOT NULL,
  search  tsvector GENERATED ALWAYS AS (
    setweight(to_tsvector('english', title || ' ' || heading), 'A') ||
    setweight(to_tsvector('english', body), 'B')
  ) STORED,
  PRIMARY KEY (id, section)
);
CREATE INDEX ON app.articles USING gin (search);

-- "scope" separates worlds: 'live' for the chat page, one unique value per test question.
-- A refund requested during a model check is therefore invisible to customers and to other tests.
CREATE TABLE app.refunds (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  scope      text NOT NULL,
  reference  text NOT NULL REFERENCES app.transactions,
  summary    text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (scope, reference)                     -- one refund per transaction, even in a race
);

CREATE TABLE app.tickets (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  scope      text NOT NULL,
  session_id text NOT NULL,
  reason     text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- What the bot really did, written by the tools themselves and not reported by the model.
CREATE TABLE app.tool_calls (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  session_id text  NOT NULL,
  turn_id    text  NOT NULL,
  name       text  NOT NULL,
  arguments  jsonb NOT NULL,
  result     jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON app.tool_calls (turn_id);
CREATE INDEX ON app.tool_calls (session_id);

CREATE TABLE app.check_questions (
  id       text PRIMARY KEY,
  question text NOT NULL
);

CREATE TABLE app.check_runs (
  id          text PRIMARY KEY,
  old_model   text NOT NULL,
  new_model   text NOT NULL,
  extra_rule  text NOT NULL DEFAULT '',
  decision    text,                             -- null while the run is in progress
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE app.check_results (
  run_id      text NOT NULL REFERENCES app.check_runs ON DELETE CASCADE,
  question_id text NOT NULL,
  question    text NOT NULL,
  old_reply   text NOT NULL,
  new_reply   text NOT NULL,
  old_tools   jsonb NOT NULL,
  new_tools   jsonb NOT NULL,
  severity    text NOT NULL CHECK (severity IN ('none', 'low', 'medium', 'high', 'unjudged')),
  found_by    text NOT NULL CHECK (found_by IN ('code', 'judge')),
  reason      text NOT NULL,
  PRIMARY KEY (run_id, question_id)
);
