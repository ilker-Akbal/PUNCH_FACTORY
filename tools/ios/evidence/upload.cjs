const { createHash } = require('node:crypto')
const { readFileSync } = require('node:fs')
const { resolve } = require('node:path')
const { spawnSync } = require('node:child_process')
const { setTimeout: delay } = require('node:timers/promises')

// Official actions/upload-artifact v7.0.2, pinned in ios.yml. Run the
// unmodified Node 24 entry point. Never retry a blob transfer or finalize.
const digest = 'c0e58b240360573e6d6c82ea1bb22deff4f85883e00211a52bd27822c3a22617'

function verifySource(bytes) {
  if (createHash('sha256').update(bytes).digest('hex') !== digest)
    throw new Error('Unexpected GitHub uploader revision')
}

function confirmed(output) {
  // @actions/core writes multiline outputs using a fresh delimiter per field.
  return /^artifact-id<<([^\r\n]+)\r?\n[1-9][0-9]*\r?\n\1\r?$/m.test(output) &&
    /^artifact-digest<<([^\r\n]+)\r?\n(?:sha256:)?[a-f0-9]{64}\r?\n\1\r?$/m.test(output)
}

async function upload(attempt, readOutput, wait) {
  for (let n = 1; n <= 2; n++) {
    const {status, stdout, stderr, error, signal} = attempt()
    if (error || signal || status == null) throw new Error('Uploader process failed')
    const output = readOutput()
    if (status === 0) {
      if (!confirmed(output)) throw new Error('Missing artifact ID or digest')
      return n
    }
    // Keep raw HTTP diagnostics, signed URLs and runner credentials private.
    const failure = String(stdout) + '\n' + String(stderr)
    const timeout = /Failed to CreateArtifact: Failed to make request after \d+ attempts: Request timeout: \/twirp\/github\.actions\.results\.api\.v1\.ArtifactService\/CreateArtifact/.test(failure)
    if (!timeout || output.trim() || n === 2) {
      const phase = failure.match(/Failed to (CreateArtifact|FinalizeArtifact):/)?.[1] || 'upload'
      throw new Error(phase + (timeout ? ' timeout' : ' failed'))
    }
    console.log('CreateArtifact timed out. Waiting 45 seconds before one more creation attempt.')
    await wait(45000)
  }
}

async function main() {
  const entry = resolve(process.env.GITHUB_WORKSPACE, '.pf-uploader/dist/upload/index.js')
  verifySource(readFileSync(entry))
  const output = () => readFileSync(process.env.GITHUB_OUTPUT, 'utf8')
  if (output().trim()) throw new Error('Unexpected prior upload output')
  const env = {
    ...process.env,
    'INPUT_IF-NO-FILES-FOUND': 'error',
    'INPUT_RETENTION-DAYS': '14',
    'INPUT_COMPRESSION-LEVEL': '6',
    'INPUT_INCLUDE-HIDDEN-FILES': 'false',
    INPUT_ARCHIVE: 'true',
    INPUT_OVERWRITE: 'false'
  }
  const count = await upload(() => spawnSync(process.execPath, [entry], {
    env, timeout: 360000, killSignal: 'SIGKILL', encoding: 'utf8', maxBuffer: 4194304
  }), output, delay)
  console.log('Evidence uploaded with an artifact ID and SHA-256 digest on attempt ' + count)
}

if (require.main === module) main().catch(e => {
  const safe = /^(?:Unexpected GitHub uploader revision|Missing artifact ID or digest|Uploader process failed|Unexpected prior upload output|(?:CreateArtifact|FinalizeArtifact|upload) (?:timeout|failed))$/
  console.error('::error::' + (safe.test(e.message) ? e.message : 'Evidence upload failed'))
  process.exitCode = 1
})
module.exports = { confirmed, upload, verifySource }
