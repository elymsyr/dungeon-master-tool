// github.ts: webhook imzası ve olay → RPC eşlemesi.
//
//   npm run check
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { githubAction, subjectOf, verifyGithubSignature } from './src/github.ts';

const secret = 'gh-test', body = '{"zen":"x"}';
const sig = 'sha256=' + createHmac('sha256', secret).update(body).digest('hex');
assert.equal(verifyGithubSignature(secret, sig, body), true);
assert.equal(verifyGithubSignature(secret, sig.toUpperCase(), body), true, 'büyük harf');
assert.equal(verifyGithubSignature(secret, sig, body + ' '), false, 'gövde');
assert.equal(verifyGithubSignature('baska', sig, body), false, 'secret');
assert.equal(verifyGithubSignature(secret, sig.slice(7), body), false, 'önek yok');
assert.equal(verifyGithubSignature(secret, null, body), false, 'başlık yok');

const owner = { id: 1, login: 'elymsyr' };
const fan = { id: 42, login: 'fan', type: 'User' };
assert.deepEqual(githubAction('star', { action: 'created', sender: fan }), {
  rpc: 'github_sync_star', args: { p_github_user_id: '42', p_login: 'fan', p_starred: true },
});
assert.equal(githubAction('star', { action: 'deleted', sender: fan }).args.p_starred, false);
assert.equal(githubAction('star', { action: 'created', sender: {} }), null, 'id yok');
assert.equal(githubAction('ping', { sender: fan }), null);
assert.deepEqual(githubAction('fork', { sender: fan, forkee: { owner: fan } }), {
  rpc: 'github_sync_fork', args: { p_github_user_id: '42', p_login: 'fan' },
});
assert.equal(githubAction('fork', { sender: {} }), null, 'fork id yok');
assert.equal(githubAction('watch', { action: 'started', sender: fan }), null, 'watch yok sayılır');

const closed = (over = {}, issue = {}) => ({
  action: 'closed', sender: owner, repository: { owner },
  issue: { number: 7, state_reason: 'completed', user: fan, ...issue }, ...over,
});
assert.deepEqual(githubAction('issues', closed()), {
  rpc: 'github_issue_completed', args: { p_issue_number: 7, p_author_id: '42', p_author_login: 'fan' },
});
assert.equal(githubAction('issues', closed({}, { state_reason: 'not_planned' })), null, 'not planned');
assert.equal(githubAction('issues', closed({ sender: fan })), null, 'sahibi kapatmadı');
assert.equal(githubAction('issues', closed({}, { user: owner })), null, 'sahibin kendi issue\'su');
assert.equal(githubAction('issues', closed({}, { user: { id: 9, login: 'bot', type: 'Bot' } })), null, 'bot');
assert.equal(githubAction('issues', closed({}, { pull_request: {} })), null, 'PR');
assert.equal(githubAction('issues', closed({ action: 'reopened' })), null, 'reopened');
console.log('github OK');

// subjectOf: e-postası çekilecek kişi (migration 126).
assert.equal(subjectOf(githubAction('star', { action: 'created', sender: fan })), '42');
assert.equal(subjectOf(githubAction('fork', { sender: fan })), '42');
assert.equal(subjectOf(githubAction('issues', closed())), '42', 'issue sahibi, kapatan değil');
