module uim.neko.persistence.storages.memory;

import core.sync.mutex : Mutex;
import uim.neko.ports.storages.blob;

/// BlobStorage in memory (tests, demos; content is lost on restart)
class MemoryBlobStorage : BlobStorage
{
    private ubyte[][string] blobs;
    private Mutex mtx;

    this() { mtx = new Mutex; }

    void put(string key, const(ubyte)[] data) { mtx.lock(); scope (exit) mtx.unlock(); blobs[key] = data.dup; }

    ubyte[] get(string key)
    {
        mtx.lock(); scope (exit) mtx.unlock();
        if (auto b = key in blobs) return (*b).dup;
        throw new Exception("blob not found: " ~ key);
    }

    bool exists(string key) { mtx.lock(); scope (exit) mtx.unlock(); return (key in blobs) !is null; }

    bool remove(string key) { mtx.lock(); scope (exit) mtx.unlock(); return blobs.remove(key); }
}
