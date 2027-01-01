use loom_bridge::{LoomBridgeAnswer, border, bytes, find, keep};
use std::sync::Mutex;
use telegram_video_message::{Effect, Event, Machine, Phase, Take};

const MAX_ITEMS: usize = 1024;
const MAX_STRING: usize = 1 << 20;

struct Reader<'a> {
    bytes: &'a [u8],
    offset: usize,
}

impl<'a> Reader<'a> {
    fn new(bytes: &'a [u8]) -> Self {
        Self { bytes, offset: 0 }
    }

    fn byte(&mut self) -> Option<u8> {
        let byte = *self.bytes.get(self.offset)?;
        self.offset += 1;
        Some(byte)
    }

    fn u32(&mut self) -> Option<u32> {
        let end = self.offset.checked_add(4)?;
        let bytes = self.bytes.get(self.offset..end)?;
        self.offset = end;
        Some(u32::from_le_bytes(bytes.try_into().ok()?))
    }

    fn i64(&mut self) -> Option<i64> {
        let end = self.offset.checked_add(8)?;
        let bytes = self.bytes.get(self.offset..end)?;
        self.offset = end;
        Some(i64::from_le_bytes(bytes.try_into().ok()?))
    }

    fn f64(&mut self) -> Option<f64> {
        self.i64().map(|value| f64::from_bits(value as u64))
    }

    fn string(&mut self) -> Option<String> {
        let length = usize::try_from(self.u32()?).ok()?;
        if length > MAX_STRING {
            return None;
        }
        let end = self.offset.checked_add(length)?;
        let bytes = self.bytes.get(self.offset..end)?;
        self.offset = end;
        String::from_utf8(bytes.to_vec()).ok()
    }

    fn text(&mut self) -> Option<&'a str> {
        let length = usize::try_from(self.u32()?).ok()?;
        if length > MAX_STRING {
            return None;
        }
        let end = self.offset.checked_add(length)?;
        let bytes = self.bytes.get(self.offset..end)?;
        self.offset = end;
        std::str::from_utf8(bytes).ok()
    }

    fn take(&mut self) -> Option<Take> {
        Some(Take {
            path: self.string()?,
            seconds: self.f64()?,
        })
    }
}

fn decode(input: &[u8]) -> Option<Event<'_>> {
    let mut reader = Reader::new(input);
    let event = match reader.byte()? {
        0 => Event::Start,
        1 => {
            let count = usize::try_from(reader.u32()?).ok()?;
            if count > MAX_ITEMS {
                return None;
            }
            Event::Restore(
                (0..count)
                    .map(|_| reader.take())
                    .collect::<Option<Vec<_>>>()?,
            )
        }
        2 => Event::Ready,
        3 => Event::Prepared,
        4 => Event::Elapsed(reader.f64()?),
        5 => Event::Ended(reader.f64()?),
        6 => {
            let id = reader.i64()?;
            let take = if reader.byte()? == 0 {
                None
            } else {
                Some(reader.take()?)
            };
            Event::Joined(id, take)
        }
        7 => Event::Pause,
        8 => Event::Resume(reader.text()?),
        9 => {
            let start = reader.f64()?;
            let end = reader.f64()?;
            Event::Trim(start..end, reader.text()?)
        }
        10 => Event::Stop,
        11 => Event::Cancel,
        12 => Event::DeviceLost,
        13 => Event::Failure,
        _ => return None,
    };
    (reader.offset == input.len()).then_some(event)
}

fn append_string(output: &mut Vec<u8>, value: &str) -> Option<()> {
    let length = u32::try_from(value.len()).ok()?;
    output.extend_from_slice(&length.to_le_bytes());
    output.extend_from_slice(value.as_bytes());
    Some(())
}

fn append_take(output: &mut Vec<u8>, take: &Take) -> Option<()> {
    append_string(output, &take.path)?;
    output.extend_from_slice(&take.seconds.to_bits().to_le_bytes());
    Some(())
}

fn append_phase(output: &mut Vec<u8>, phase: Phase) {
    output.push(phase as u8);
}

fn effects(effects: Vec<Effect>) -> Option<Vec<u8>> {
    let mut output = Vec::new();
    output.extend_from_slice(&u32::try_from(effects.len()).ok()?.to_le_bytes());
    for effect in effects {
        match effect {
            Effect::OpenCapture => output.push(0),
            Effect::CloseCapture => output.push(1),
            Effect::Begin(path) => {
                output.push(2);
                append_string(&mut output, &path)?;
            }
            Effect::End => output.push(3),
            Effect::Join {
                id,
                paths,
                range,
                path,
            } => {
                output.push(4);
                output.extend_from_slice(&id.to_le_bytes());
                output.extend_from_slice(&u32::try_from(paths.len()).ok()?.to_le_bytes());
                for path in paths {
                    append_string(&mut output, &path)?;
                }
                match range {
                    Some(range) => {
                        output.push(1);
                        output.extend_from_slice(&range.start.to_bits().to_le_bytes());
                        output.extend_from_slice(&range.end.to_bits().to_le_bytes());
                    }
                    None => output.push(0),
                }
                append_string(&mut output, &path)?;
            }
            Effect::AbandonJoin => output.push(5),
            Effect::Publish(phase) => {
                output.push(6);
                append_phase(&mut output, phase);
            }
            Effect::NotStored { seconds, sent } => {
                output.push(7);
                match seconds {
                    Some(seconds) => {
                        output.push(1);
                        output.extend_from_slice(&seconds.to_bits().to_le_bytes());
                    }
                    None => output.push(0),
                }
                output.push(u8::from(sent));
            }
            Effect::Remove(paths) => {
                output.push(8);
                output.extend_from_slice(&u32::try_from(paths.len()).ok()?.to_le_bytes());
                for path in paths {
                    append_string(&mut output, &path)?;
                }
            }
        }
    }
    Some(output)
}

fn state(machine: &Machine) -> Option<Vec<u8>> {
    let mut output = Vec::new();
    append_phase(&mut output, machine.phase());
    output.push(
        u8::from(machine.is_ending())
            | (u8::from(machine.trimming()) << 1)
            | (u8::from(machine.original_take()) << 2),
    );
    output.extend_from_slice(&machine.completed().to_bits().to_le_bytes());
    output.extend_from_slice(&machine.total().to_bits().to_le_bytes());
    match machine.result() {
        Some(take) => {
            output.push(1);
            append_take(&mut output, take)?;
        }
        None => output.push(0),
    }
    output.extend_from_slice(&u32::try_from(machine.files().len()).ok()?.to_le_bytes());
    for path in machine.files() {
        append_string(&mut output, path)?;
    }
    output.extend_from_slice(&u32::try_from(machine.segments().len()).ok()?.to_le_bytes());
    for take in machine.segments() {
        append_take(&mut output, take)?;
    }
    Some(output)
}

fn open(_: u64, input: &[u8]) -> LoomBridgeAnswer {
    let Ok(path) = String::from_utf8(input.to_vec()) else {
        return bytes(|| None);
    };
    keep(|_| 0, || Some(Mutex::new(Machine::new(&path))))
}

fn step(id: u64, input: &[u8]) -> LoomBridgeAnswer {
    bytes(|| {
        let event = decode(input)?;
        let machine = find::<Mutex<Machine>>(id)?;
        let mut machine = machine.lock().ok()?;
        effects(machine.handle(event))
    })
}

fn query(id: u64, _: &[u8]) -> LoomBridgeAnswer {
    bytes(|| {
        let machine = find::<Mutex<Machine>>(id)?;
        let machine = machine.lock().ok()?;
        state(&machine)
    })
}

border! {
    answer telegram_video_message_open = open;
    answer telegram_video_message_step = step;
    answer telegram_video_message_query = query;
}
