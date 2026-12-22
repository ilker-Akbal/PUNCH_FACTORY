const { test } = require('node:test')
const assert = require('node:assert/strict')
const { upload, verifySource, confirmed } = require('./upload.cjs')

const created = 'artifact-id<<id\n123\nid\nartifact-digest<<hash\n' + 'a'.repeat(64) + '\nhash\n'
const timeout = {status: 1, stdout: '::error::Failed to CreateArtifact: Failed to make request after 5 attempts: Request timeout: /twirp/github.actions.results.api.v1.ArtifactService/CreateArtifact'}
const ok = {status: 0}

test('normal success requires the artifact ID and digest', async () => {
  assert.equal(await upload(() => ok, () => created, assert.fail), 1)
  assert.ok(confirmed(created.replaceAll('\n', '\r\n')))
  for (const output of ['', created.replace('123', '0'), created.replace('a'.repeat(64), 'bad')])
    await assert.rejects(upload(() => ok, () => output, assert.fail), /Missing artifact/)
  assert.throws(() => verifySource(Buffer.from('changed')), /revision/)
})

test('the observed CreateArtifact timeout gets just one delayed retry', async () => {
  let calls = 0
  const waits = []
  assert.equal(await upload(() => ++calls === 1 ? timeout : ok,
    () => calls === 2 ? created : '', ms => waits.push(ms)), 2)
  assert.deepEqual(waits, [45000])
  calls = 0
  await assert.rejects(upload(() => { calls++; return timeout }, () => '', async () => {}), /timeout/)
  assert.equal(calls, 2)
})

test('other failures, partial outputs and ambiguous completion stop immediately', async () => {
  for (const result of [
    {status: 1, stdout: timeout.stdout.replaceAll('CreateArtifact', 'FinalizeArtifact')},
    {status: 1, stderr: 'quota exceeded'}, {status: 1, stderr: 'artifact already exists'},
    {status: 1, stderr: 'no files'}, {status: null, signal: 'SIGKILL'}, {status: 1, error: Error()}
  ]) await assert.rejects(upload(() => result, () => '', assert.fail), /failed/)
  await assert.rejects(upload(() => timeout, () => 'partial', assert.fail), /timeout/)
})
