module uim.neko.ports.storages.blob;

/// Driven port: low-level binary store addressed by opaque keys (filesystem, memory, S3, ...)
interface BlobStorage
{
    /// Stores data under key (overwrites)
    void put(string key, const(ubyte)[] data);
    /// Throws if the key does not exist
    ubyte[] get(string key);
    bool exists(string key);
    /// Returns false if the key did not exist
    bool remove(string key);
}
