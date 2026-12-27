// Loads the iPhone game's SimCore (built as WebAssembly by desktop/scripts/build-wasm.sh) and talks to it:
// one JSON request in, one JSON reply out. See desktop/swift/Sources/SimBridge/Bridge.swift.

// The few WASI calls Swift's runtime makes, with no files: clocks, random numbers and printing to the console.
function wasiImports(getMemory) {
  const ENOSYS = 52, EBADF = 8, SUCCESS = 0;
  const view = () => new DataView(getMemory().buffer);
  const bytes = () => new Uint8Array(getMemory().buffer);
  const decoder = new TextDecoder();
  const lines = { 1: '', 2: '' };
  return {
    args_get: () => SUCCESS,
    args_sizes_get: (argc, size) => { view().setUint32(argc, 0, true); view().setUint32(size, 0, true); return SUCCESS; },
    environ_get: () => SUCCESS,
    environ_sizes_get: (count, size) => { view().setUint32(count, 0, true); view().setUint32(size, 0, true); return SUCCESS; },
    clock_res_get: (_id, out) => { view().setBigUint64(out, 1000n, true); return SUCCESS; },
    clock_time_get: (id, _precision, out) => {
      const ns = id === 0 ? BigInt(Date.now()) * 1000000n : BigInt(Math.round(performance.now() * 1e6));
      view().setBigUint64(out, ns, true);
      return SUCCESS;
    },
    random_get: (ptr, len) => { crypto.getRandomValues(bytes().subarray(ptr, ptr + len)); return SUCCESS; },
    fd_write: (fd, iovs, count, written) => {
      let total = 0;
      for (let i = 0; i < count; i++) {
        const p = view().getUint32(iovs + i * 8, true), n = view().getUint32(iovs + i * 8 + 4, true);
        if (fd === 1 || fd === 2) {
          lines[fd] += decoder.decode(bytes().slice(p, p + n));
          const parts = lines[fd].split('\n');
          lines[fd] = parts.pop();
          for (const line of parts) (fd === 2 ? console.warn : console.log)('[SimCore]', line);
        }
        total += n;
      }
      view().setUint32(written, total, true);
      return SUCCESS;
    },
    fd_fdstat_get: (fd, out) => {
      if (fd > 2) return EBADF;
      const v = view();
      v.setUint8(out, 2); v.setUint16(out + 2, 0, true);
      v.setBigUint64(out + 8, 0xffffffffn, true); v.setBigUint64(out + 16, 0xffffffffn, true);
      return SUCCESS;
    },
    fd_prestat_get: () => EBADF,
    fd_prestat_dir_name: () => EBADF,
    proc_exit: (code) => { throw new Error(`SimCore exited (${code})`); },
    poll_oneoff: () => ENOSYS,
    // No files: everything else says "not supported".
    ...Object.fromEntries(['fd_close', 'fd_fdstat_set_flags', 'fd_filestat_get', 'fd_filestat_set_size', 'fd_pread',
      'fd_read', 'fd_readdir', 'fd_seek', 'fd_sync', 'fd_tell', 'path_create_directory', 'path_filestat_get',
      'path_filestat_set_times', 'path_link', 'path_open', 'path_readlink', 'path_remove_directory', 'path_rename',
      'path_symlink', 'path_unlink_file'].map((n) => [n, () => ENOSYS])),
  };
}

export class SimCore {
  static async load(url = new URL('../sim/simcore.wasm', import.meta.url)) {
    let memory = null;
    const imports = { wasi_snapshot_preview1: wasiImports(() => memory) };
    const response = await fetch(url);
    const { instance } = await WebAssembly.instantiateStreaming
      ? await WebAssembly.instantiateStreaming(response, imports)
      : await WebAssembly.instantiate(await response.arrayBuffer(), imports);
    memory = instance.exports.memory;
    instance.exports._initialize();
    return new SimCore(instance.exports);
  }

  constructor(exports) {
    this.ex = exports;
    this.encoder = new TextEncoder();
    this.decoder = new TextDecoder();
  }

  /** Sends {op, ...fields} and returns the reply object. */
  call(op, fields = {}) {
    const bytes = this.encoder.encode(JSON.stringify({ op, ...fields }));
    const ptr = this.ex.bridge_alloc(bytes.length);
    new Uint8Array(this.ex.memory.buffer, ptr, bytes.length).set(bytes);
    const result = this.ex.bridge_call(ptr, bytes.length);
    const text = this.decoder.decode(new Uint8Array(this.ex.memory.buffer, result, this.ex.bridge_result_len()));
    const reply = JSON.parse(text);
    if (reply.error) console.error('SimCore:', op, reply.error);
    return reply;
  }
}
