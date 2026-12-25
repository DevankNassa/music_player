use super::{error::AudioTagsError, tag::Tag};
use lofty::{
    aac::AacFile,
    config::{ParseOptions, WriteOptions},
    file::{AudioFile, FileType, TaggedFile, TaggedFileExt},
    id3::v2::Id3v2Tag,
    iff::wav::WavFile,
    mpeg::MpegFile,
    probe::Probe,
    tag::{items::Timestamp, Accessor, ItemKey, TagExt},
};

/// Returns a `TaggedFile` at the given path.
fn get_file(path: &str) -> Result<TaggedFile, AudioTagsError> {
    match Probe::open(path) {
        Ok(file) => match file.read() {
            Ok(file) => Ok(file),
            Err(err) => Err(AudioTagsError::OpenFile {
                message: err.to_string(),
            }),
        },
        Err(_) => Err(AudioTagsError::InvalidPath),
    }
}

pub fn read(path: String) -> Result<Tag, AudioTagsError> {
    let file = get_file(&path)?;

    let tag = match file.primary_tag() {
        Some(primary_tag) => Ok(primary_tag),
        None => match file.first_tag() {
            Some(first_tag) => Ok(first_tag),
            None => Err(AudioTagsError::NoTags),
        },
    }?;

    let mut tag = Tag::from(tag);
    let duration = file.properties().duration().as_secs() as u32;
    tag.duration = Some(duration);

    Ok(tag)
}

/// Sets, or with `None` or an empty text removes, a text field.
fn put(tag: &mut lofty::tag::Tag, key: ItemKey, value: Option<String>) {
    match value {
        Some(value) if !value.is_empty() => {
            tag.insert_text(key, value);
        }
        _ => tag.remove_key(key),
    }
}

/// The ID3v2 tag of a file that has one, frame for frame.
fn id3v2_of(path: &str, file_type: FileType) -> Option<Id3v2Tag> {
    let mut file = std::fs::File::open(path).ok()?;
    let options = ParseOptions::new().read_properties(false);
    match file_type {
        FileType::Mpeg => MpegFile::read_from(&mut file, options).ok()?.id3v2().cloned(),
        FileType::Wav => WavFile::read_from(&mut file, options).ok()?.id3v2().cloned(),
        FileType::Aac => AacFile::read_from(&mut file, options).ok()?.id3v2().cloned(),
        _ => None,
    }
}

/// Changes the fields of `data` that differ from what's in the file.
///
/// Patched: upstream deletes every tag in the file and writes back only the
/// fields it knows, which lost the composer, comments, ISRC, ReplayGain, full
/// dates and more. Here a field that isn't changing isn't touched, and lofty
/// carries along the ones it has no name for.
///
/// This rewrites the file in place. Callers should pass a copy and swap it
/// in afterwards, so a write cut short can't damage the song.
pub fn write(path: String, data: Tag) -> Result<(), AudioTagsError> {
    let mut file = get_file(&path)?;

    // If there is no data to be written, remove the tags.
    if data.is_empty() {
        for tag in file.tags() {
            if let Err(err) = tag.remove_from_path(&path, WriteOptions::default()) {
                return Err(AudioTagsError::Write {
                    message: format!("Could not remove existing tag. {err:?}"),
                });
            }
        }
        return Ok(());
    }

    let file_type = file.file_type();
    let primary = file.primary_tag_type();
    if file.primary_tag().is_none() {
        // Start from the tag `read` shows, such as an old ID3v1 one.
        let mut tag = file
            .first_tag()
            .cloned()
            .unwrap_or_else(|| lofty::tag::Tag::new(primary));
        tag.re_map(primary);
        file.insert_tag(tag);
    }
    let tag = file.primary_tag_mut().unwrap();
    let old = Tag {
        duration: data.duration,
        ..Tag::from(&*tag)
    };

    // Only the genre changes when the app saves tags. In ID3 that's done on
    // the frames themselves, because the general tag rounds star ratings.
    if (Tag {
        genre: old.genre.clone(),
        ..data.clone()
    }) == old
    {
        if let Some(mut id3v2) = id3v2_of(&path, file_type) {
            match data.genre.filter(|genre| !genre.is_empty()) {
                Some(genre) => id3v2.set_genre(genre),
                None => id3v2.remove_genre(),
            }
            return written(id3v2.save_to_path(&path, WriteOptions::default()));
        }
    }

    if data.title != old.title {
        put(tag, ItemKey::TrackTitle, data.title);
    }
    if data.track_artist != old.track_artist {
        put(tag, ItemKey::TrackArtist, data.track_artist);
    }
    if data.album != old.album {
        put(tag, ItemKey::AlbumTitle, data.album);
    }
    if data.album_artist != old.album_artist {
        put(tag, ItemKey::AlbumArtist, data.album_artist);
    }
    if data.year != old.year {
        match data.year {
            Some(year) => tag.set_date(Timestamp {
                year: year as u16,
                ..Default::default()
            }),
            None => tag.remove_date(),
        }
    }
    if data.track_number != old.track_number {
        match data.track_number {
            Some(number) => tag.set_track(number),
            None => tag.remove_track(),
        }
    }
    if data.track_total != old.track_total {
        match data.track_total {
            Some(total) => tag.set_track_total(total),
            None => tag.remove_track_total(),
        }
    }
    if data.disc_number != old.disc_number {
        match data.disc_number {
            Some(number) => tag.set_disk(number),
            None => tag.remove_disk(),
        }
    }
    if data.disc_total != old.disc_total {
        match data.disc_total {
            Some(total) => tag.set_disk_total(total),
            None => tag.remove_disk_total(),
        }
    }
    if data.genre != old.genre {
        put(tag, ItemKey::Genre, data.genre);
    }
    if data.lyrics != old.lyrics {
        put(tag, ItemKey::Lyrics, data.lyrics);
    }
    if data.bpm != old.bpm {
        tag.remove_key(ItemKey::Bpm);
        tag.remove_key(ItemKey::IntegerBpm);
        if let Some(bpm) = data.bpm {
            if !tag.insert_text(ItemKey::Bpm, bpm.to_string()) {
                tag.insert_text(ItemKey::IntegerBpm, (bpm as u32).to_string());
            }
        }
    }

    if data.pictures != old.pictures {
        while !tag.pictures().is_empty() {
            tag.remove_picture(0);
        }
        for picture in data.pictures {
            let mut new = lofty::picture::Picture::unchecked(picture.bytes)
                .pic_type(picture.picture_type.into());
            if let Some(mime_type) = picture.mime_type {
                new = new.mime_type(mime_type.into());
            }
            tag.push_picture(new.build());
        }
    }

    written(tag.save_to_path(&path, WriteOptions::default()))
}

fn written<E: std::fmt::Debug>(result: Result<(), E>) -> Result<(), AudioTagsError> {
    result.map_err(|err| AudioTagsError::Write {
        message: format!("Failed to write tag to file. {err:?}"),
    })
}
