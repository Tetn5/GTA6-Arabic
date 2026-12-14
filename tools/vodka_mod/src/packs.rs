use std::path::Path;

const LAR1_MAGIC: &[u8; 4] = b"LAR1";
const LAR1_VERSION: u32 = 1;
const LAR1_HEADER_SIZE: usize = 16;
const LAR1_ENTRY_SIZE: usize = 12;

const LAF1_MAGIC: &[u8; 4] = b"LAF1";
const LAF1_VERSION: u32 = 1;
const LAF1_HEADER_SIZE: usize = 16;
const LAF1_CHUNK_SIZE: usize = 16;

#[derive(Debug, Clone, Copy)]
pub struct LarEntry {
    pub hash: u32,
    pub offset: u32,
    pub len: u32,
}

/// Verified in-memory `LAR1` lookup table (`joaat32 hash -> NUL-terminated UTF-8`).
#[derive(Debug)]
pub struct LarPack {
    pub shape_rtl: bool,
    pub entries: Vec<LarEntry>,
    blob: Vec<u8>,
}

impl LarPack {
    pub fn from_bytes(data: Vec<u8>) -> Result<Self, String> {
        if data.len() < LAR1_HEADER_SIZE {
            return Err(format!("LAR1 shorter than {LAR1_HEADER_SIZE} bytes"));
        }
        if &data[0..4] != LAR1_MAGIC {
            return Err("unexpected LAR1 magic".to_owned());
        }
        let version = u32::from_le_bytes(data[4..8].try_into().unwrap());
        if version != LAR1_VERSION {
            return Err(format!("unsupported LAR1 version: {version}"));
        }
        let count = u32::from_le_bytes(data[8..12].try_into().unwrap()) as usize;
        let flags = u32::from_le_bytes(data[12..16].try_into().unwrap());
        let index_bytes = count
            .checked_mul(LAR1_ENTRY_SIZE)
            .ok_or_else(|| "LAR1 entry count overflow".to_owned())?;
        let blob_start = LAR1_HEADER_SIZE
            .checked_add(index_bytes)
            .ok_or_else(|| "LAR1 header+index overflow".to_owned())?;
        if blob_start > data.len() {
            return Err("LAR1 truncated inside index table".to_owned());
        }

        let mut entries = Vec::with_capacity(count);
        let mut prev_hash: Option<u32> = None;
        let blob_len = data.len() - blob_start;
        for i in 0..count {
            let base = LAR1_HEADER_SIZE + i * LAR1_ENTRY_SIZE;
            let hash = u32::from_le_bytes(data[base..base + 4].try_into().unwrap());
            let offset = u32::from_le_bytes(data[base + 4..base + 8].try_into().unwrap());
            let len = u32::from_le_bytes(data[base + 8..base + 12].try_into().unwrap());

            if let Some(prev) = prev_hash
                && hash <= prev
            {
                return Err(format!(
                    "LAR1 index not strictly ascending at slot {i}: {prev:#x} -> {hash:#x}"
                ));
            }
            let end = (offset as usize)
                .checked_add(len as usize)
                .ok_or_else(|| format!("LAR1 span overflow at slot {i}"))?;
            if end >= blob_len || data[blob_start + end] != 0 {
                return Err(format!("LAR1 missing NUL terminator at slot {i}"));
            }
            prev_hash = Some(hash);
            entries.push(LarEntry { hash, offset, len });
        }

        let blob = data[blob_start..].to_vec();
        Ok(Self {
            shape_rtl: (flags & 1) != 0,
            entries,
            blob,
        })
    }

    pub fn load(path: &Path) -> Result<Self, String> {
        let bytes = std::fs::read(path)
            .map_err(|e| format!("reading LAR1 pack {}: {e}", path.display()))?;
        Self::from_bytes(bytes)
    }

    /// Returns a NUL-terminated UTF-8 string pointer and byte length inside `self.blob`.
    #[inline]
    pub fn lookup_cstr(&self, hash: u32) -> Option<(*const u8, usize)> {
        let idx = self.entries.binary_search_by_key(&hash, |e| e.hash).ok()?;
        let entry = self.entries[idx];
        let start = entry.offset as usize;
        let len = entry.len as usize;
        let slice = self.blob.get(start..start + len + 1)?;
        if slice[len] != 0 {
            return None;
        }
        Some((slice.as_ptr(), len))
    }
}

#[derive(Debug, Clone, Copy)]
pub struct FontChunk {
    pub rpf_offset: u64,
    pub gfx_offset: usize,
    pub chunk_len: usize,
}

/// Verified in-memory `LAF1` Scaleform GFx font patch (`gfxfontlib_efigs` inside `data.rpf`).
#[derive(Debug)]
pub struct LarFontPack {
    pub chunks: Vec<FontChunk>,
    pub min_rpf_offset: u64,
    pub max_rpf_offset: u64,
    pub gfx: Vec<u8>,
}

impl LarFontPack {
    pub fn from_bytes(data: Vec<u8>) -> Result<Self, String> {
        if data.len() < LAF1_HEADER_SIZE {
            return Err(format!("LAF1 shorter than {LAF1_HEADER_SIZE} bytes"));
        }
        if &data[0..4] != LAF1_MAGIC {
            return Err("unexpected LAF1 magic".to_owned());
        }
        let version = u32::from_le_bytes(data[4..8].try_into().unwrap());
        if version != LAF1_VERSION {
            return Err(format!("unsupported LAF1 version: {version}"));
        }
        let chunk_count = u32::from_le_bytes(data[8..12].try_into().unwrap()) as usize;
        let gfx_len = u32::from_le_bytes(data[12..16].try_into().unwrap()) as usize;
        let table_bytes = chunk_count
            .checked_mul(LAF1_CHUNK_SIZE)
            .ok_or_else(|| "LAF1 chunk count overflow".to_owned())?;
        let payload_start = LAF1_HEADER_SIZE
            .checked_add(table_bytes)
            .ok_or_else(|| "LAF1 header+table overflow".to_owned())?;
        let total_expected = payload_start
            .checked_add(gfx_len)
            .ok_or_else(|| "LAF1 payload overflow".to_owned())?;
        if total_expected != data.len() {
            return Err(format!(
                "LAF1 size mismatch: expected {total_expected}, got {}",
                data.len()
            ));
        }

        let mut chunks = Vec::with_capacity(chunk_count);
        let mut min_rpf_offset = u64::MAX;
        let mut max_rpf_offset = 0u64;
        for i in 0..chunk_count {
            let base = LAF1_HEADER_SIZE + i * LAF1_CHUNK_SIZE;
            let rpf_offset = u64::from_le_bytes(data[base..base + 8].try_into().unwrap());
            let gfx_offset = u32::from_le_bytes(data[base + 8..base + 12].try_into().unwrap()) as usize;
            let chunk_len = u32::from_le_bytes(data[base + 12..base + 16].try_into().unwrap()) as usize;
            let end = gfx_offset
                .checked_add(chunk_len)
                .ok_or_else(|| format!("LAF1 chunk {i} span overflow"))?;
            if end > gfx_len {
                return Err(format!("LAF1 chunk {i} out of bounds"));
            }
            min_rpf_offset = min_rpf_offset.min(rpf_offset);
            max_rpf_offset = max_rpf_offset.max(rpf_offset);
            chunks.push(FontChunk {
                rpf_offset,
                gfx_offset,
                chunk_len,
            });
        }

        let gfx = data[payload_start..].to_vec();
        if !gfx.starts_with(b"GFX") {
            return Err("LAF1 payload missing GFX magic".to_owned());
        }
        Ok(Self {
            chunks,
            min_rpf_offset,
            max_rpf_offset,
            gfx,
        })
    }

    pub fn load(path: &Path) -> Result<Self, String> {
        let bytes = std::fs::read(path)
            .map_err(|e| format!("reading LAF1 font pack {}: {e}", path.display()))?;
        Self::from_bytes(bytes)
    }

    #[inline]
    pub fn chunk_for_offset(&self, rpf_offset: u64, len: usize) -> Option<&[u8]> {
        if rpf_offset < self.min_rpf_offset || rpf_offset > self.max_rpf_offset {
            return None;
        }
        let chunk = self
            .chunks
            .iter()
            .find(|c| c.rpf_offset == rpf_offset && c.chunk_len == len)?;
        self.gfx.get(chunk.gfx_offset..chunk.gfx_offset + chunk.chunk_len)
    }
}
