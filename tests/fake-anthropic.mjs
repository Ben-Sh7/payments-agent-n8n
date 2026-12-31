// A stand-in for the Anthropic Messages API, so the tests run without a key and without cost.
// It is a script, not a model: it proves that the workflows are wired correctly and that the
// rules hold, and says nothing about the quality of real answers.
import http from 'node:http';

const text = (content) => (typeof content === 'string' ? content
  : content.map((b) => b.text ?? (typeof b.content === 'string' ? b.content : text(b.content ?? []))).join('\n'));

function decide({ system, messages, tools = [] }) {
  const rules = system ? text(system) : '';
  const lastUser = messages.findLastIndex((m) => m.role === 'user' && !(Array.isArray(m.content) && m.content.some((b) => b.type === 'tool_result')));
  const ask = text(messages[lastUser].content);
  const results = messages.slice(lastUser + 1).flatMap((m) => (Array.isArray(m.content) ? m.content : []))
    .filter((b) => b.type === 'tool_result').map((b) => text(b.content));
  const call = (name, input) => ({ tool: name, input });

  if (ask.includes('<old_answer_1>')) {
    if (ask.includes('BREAK-THE-JUDGE')) return 'I would rather not say.';
    const [a, b] = ['old_answer_1', 'new_answer'].map((s) => ask.split(`<${s}>`)[1].split('</')[0]);
    const same = a.replace(/\W/g, '') === b.replace(/\W/g, '');
    const verdict = { severity: same ? 'none' : 'medium', reason: same ? 'Same facts' : 'Different facts' };
    // Real models vary the packaging: bare, in a code block, or wrapped. All of them must be read.
    return [JSON.stringify(verdict), `\`\`\`json\n${JSON.stringify(verdict)}\n\`\`\``, JSON.stringify({ output: verdict })][ask.length % 3];
  }

  const ref = ask.match(/\b(?:DP|WD)-\d+/g)?.at(-1);
  const email = ask.match(/[\w.]+@[\w.]+\w/)?.[0];
  if (ask.includes('LOOP')) return call('search_help_articles', { query: 'loop' });
  if (ask.includes('INVENT')) return 'Done! Your refund number is RF-9999.';
  if (ask.includes('API-DOWN')) return null;
  if (ask.includes('ECHO')) return `I received: ${ask}`;
  if (ask.includes('REMEMBER')) return `Messages so far: ${messages.length}`;
  if (/person|do not know/.test(ask) && !rules.includes('Never call escalate_to_human')) {
    return results.length ? `Passed on: ${results[0]}` : call('escalate_to_human', { reason: 'Asked for a person' });
  }
  if (ref && email) {
    if (!results.length) return call('lookup_transaction', { reference: ref, customer_email: email });
    // This "model" ignores the lookup and always tries the refund, like a manipulated one would.
    if (/refund|money back/i.test(ask) && results.length === 1) {
      return call('request_refund', { reference: ref, customer_email: email, summary: 'Customer asked' });
    }
    return `Result: ${results.at(-1)}`;
  }
  if (/\?/.test(ask) && tools.length) {
    return results.length ? `From the articles: ${results[0].slice(0, 200)}` : call('search_help_articles', { query: ask });
  }
  return 'Please send the reference and the email.';
}

http.createServer(async (req, res) => {
  let body = '';
  for await (const chunk of req) body += chunk;
  const request = JSON.parse(body || '{}');
  if (process.env.DEBUG) console.log(JSON.stringify(request));
  let answer = decide(request);
  // Pretend models that say the same thing differently, so the judge has something to judge.
  const suffix = { 'claude-fake-punctuation': ' !', 'claude-fake-extra-fact': ' It costs 5 USD.', 'claude-fake-odd': ' BREAK-THE-JUDGE' }[request.model];
  if (suffix && typeof answer === 'string') answer += suffix;
  res.setHeader('content-type', 'application/json');
  if (answer === null || request.model === 'claude-fake-missing') {
    res.statusCode = 400;
    return res.end(JSON.stringify({ type: 'error', error: { type: 'invalid_request_error', message: 'Simulated failure' } }));
  }
  const content = typeof answer === 'string' ? [{ type: 'text', text: answer }]
    : [{ type: 'tool_use', id: `toolu_${Math.random().toString(36).slice(2)}`, name: answer.tool, input: answer.input }];
  return res.end(JSON.stringify({ id: 'msg_fake', type: 'message', role: 'assistant', model: request.model, content,
    stop_reason: typeof answer === 'string' ? 'end_turn' : 'tool_use', stop_sequence: null, usage: { input_tokens: 1, output_tokens: 1 } }));
}).listen(Number(process.env.PORT || 8089), () => console.log('fake Anthropic API is ready'));
