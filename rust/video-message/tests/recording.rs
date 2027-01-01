#![forbid(unsafe_code)]
use telegram_video_message::{Effect::*, Event, Event::*, Machine, Phase, Take};

fn take(path: &str, seconds: f64) -> Take {
    Take { path: path.into(), seconds }
}

fn run<'a>(machine: &mut Machine, events: impl IntoIterator<Item = Event<'a>>) -> Vec<telegram_video_message::Effect> {
    events.into_iter().fold(Vec::new(), |_, event| machine.handle(event))
}

fn recording() -> Machine {
    let mut m = Machine::new("a");
    assert_eq!(m.handle(Start), [Publish(Phase::Starting), OpenCapture]);
    assert_eq!(m.handle(Ready), [Publish(Phase::Recording), Begin("a".into())]);
    m
}

fn full_recording() -> Machine {
    let mut m = recording();
    m.handle(Prepared);
    m.handle(Elapsed(3.));
    m
}

#[test]
fn stop_waits_for_the_writer() {
    let mut m = recording();
    m.handle(Elapsed(0.5));
    assert_eq!(m.handle(Stop), [Publish(Phase::Stopping)]);
    assert_eq!(m.handle(Prepared), [End]);
    assert_eq!(m.handle(Ended(0.5)), [Publish(Phase::Finished), CloseCapture]);
    assert!(m.handle(Ended(2.)).is_empty());
    assert_eq!(m.total(), 0.5);
    m.handle(Cancel);
    assert!(m.result().is_none());
}

#[test]
fn stale_trim_does_not_remove_a_new_file() {
    let mut m = recording();
    for e in [Prepared, Pause, Ended(3.), Trim(0.0..1.0, "cut"), Trim(1.0..3.0, "second")] {
        m.handle(e);
    }
    assert!(m.handle(Joined(1, Some(Take { path: "cut".into(), seconds: 1. }))).is_empty());
    assert!(m.trimming());
    assert_eq!(
        m.handle(Joined(2, Some(Take { path: "second".into(), seconds: 2. }))),
        [Remove(vec!["cut".into()]), Publish(Phase::Paused)]
    );
    assert_eq!(m.files(), ["a", "second"]);
    assert_eq!(m.completed(), 2.);
}

#[test]
fn failed_join_keeps_the_first_longest_take() {
    let mut m = recording();
    for e in [Prepared, Pause, Ended(3.), Resume("b"), Prepared, Pause, Ended(3.)] {
        m.handle(e);
    }
    assert_eq!(m.handle(Joined(1, None)), [Publish(Phase::Paused), NotStored { seconds: Some(3.), sent: false }]);
    assert_eq!(m.result().unwrap().path, "a");
    assert_eq!(m.handle(DeviceLost), [CloseCapture]);
    assert!(m.handle(Resume("c")).is_empty());
}

#[test]
fn resume_recognizes_the_same_file_in_two_spellings() {
    let mut m = Machine::new("é");
    for e in [Start, Ready, Prepared, Pause, Ended(2.), Resume("e\u{301}")] {
        m.handle(e);
    }
    assert_eq!(m.files(), ["é"]);
    assert!(m.original_take());
    assert_eq!(m.handle(Failure), [Publish(Phase::Paused), CloseCapture, NotStored { seconds: Some(2.), sent: false }]);
}

#[test]
fn restored_segments_open_capture_only_when_resuming() {
    let mut m = Machine::new("a");
    assert_eq!(m.handle(Restore(vec![Take { path: "a".into(), seconds: 3. }])), [Publish(Phase::Paused)]);
    assert_eq!(m.handle(Resume("b")), [AbandonJoin, Publish(Phase::Starting), OpenCapture]);
    assert_eq!(m.handle(Ready), [Publish(Phase::Recording), Begin("b".into())]);
}

#[test]
fn a_failed_restored_join_does_not_keep_unopened_segments() {
    let mut m = Machine::new("a");
    assert_eq!(
        m.handle(Restore(vec![Take { path: "a".into(), seconds: 3. }, Take { path: "b".into(), seconds: 4. },])),
        [Join { id: 1, paths: vec!["a".into(), "b".into()], range: None, path: "a.joined0.mp4".into() }]
    );
    assert_eq!(m.handle(Joined(1, None)), [Publish(Phase::Failed), AbandonJoin, CloseCapture]);
    assert!(m.result().is_none());
}

#[test]
fn a_recording_is_sent_as_its_original_file() {
    let mut m = Machine::new("a");
    assert_eq!(m.handle(Start), [Publish(Phase::Starting), OpenCapture]);
    assert!(m.handle(Start).is_empty());
    assert_eq!(m.handle(Ready), [Publish(Phase::Recording), Begin("a".into())]);
    assert!(run(&mut m, [Prepared, Elapsed(1.5)]).is_empty());
    assert_eq!(m.handle(Stop), [Publish(Phase::Stopping), End]);
    assert_eq!(m.handle(Ended(1.6)), [Publish(Phase::Finished), CloseCapture]);
    assert_eq!(m.result(), Some(&take("a", 1.6)));
    assert!(m.original_take());
}

#[test]
fn pause_and_resume_join_every_segment() {
    let mut m = full_recording();
    assert_eq!(m.handle(Pause), [End]);
    assert!(m.handle(Resume("b")).is_empty());
    assert_eq!(m.handle(Ended(3.)), [Publish(Phase::Paused)]);
    assert_eq!(m.handle(Resume("b")), [AbandonJoin, Publish(Phase::Recording), Begin("b".into())]);
    assert!(!m.original_take());
    run(&mut m, [Prepared, Elapsed(2.)]);
    assert_eq!(m.total(), 5.);
    assert_eq!(
        run(&mut m, [Pause, Ended(2.)]),
        [Join { id: 1, paths: vec!["a".into(), "b".into()], range: None, path: "a.joined0.mp4".into() }]
    );
    assert_eq!(m.handle(Joined(1, Some(take("j", 5.)))), [Publish(Phase::Paused)]);
    assert_eq!(m.handle(Stop), [Publish(Phase::Stopping), AbandonJoin, Publish(Phase::Finished), CloseCapture]);
    assert_eq!(m.result().unwrap().seconds, 5.);
}

#[test]
fn resume_after_a_join_removes_only_the_joined_file() {
    let mut m = full_recording();
    run(
        &mut m,
        [
            Pause,
            Ended(3.),
            Resume("b"),
            Prepared,
            Elapsed(1.),
            Pause,
            Ended(1.),
            Joined(1, Some(take("a.joined0.mp4", 4.))),
        ],
    );
    assert_eq!(
        m.handle(Resume("c")),
        [AbandonJoin, Remove(vec!["a.joined0.mp4".into()]), Publish(Phase::Recording), Begin("c".into())]
    );
    assert_eq!(m.files(), ["a", "b", "c"]);
}

#[test]
fn stop_while_a_pause_is_pending_keeps_the_last_segment() {
    let mut m = full_recording();
    run(&mut m, [Pause]);
    assert_eq!(m.handle(Stop), [Publish(Phase::Stopping)]);
    assert_eq!(m.handle(Ended(3.)), [Publish(Phase::Finished), CloseCapture]);
}

#[test]
fn pauses_and_stops_wait_for_the_writer() {
    let mut first = Machine::new("a");
    run(&mut first, [Start, Ready]);
    assert!(first.handle(Pause).is_empty());
    assert_eq!(first.phase(), Phase::Recording);
    for stopping in [false, true] {
        let mut m = full_recording();
        run(&mut m, [Pause, Ended(3.), Resume("b")]);
        assert!(!m.handle(if stopping { Stop } else { Pause }).contains(&End));
        assert_eq!(m.handle(Prepared), [End]);
        assert_eq!(m.handle(Ended(0.)).last(), Some(if stopping { &CloseCapture } else { &Publish(Phase::Paused) }));
        assert_eq!(m.result(), Some(&take("a", 3.)));
    }
}

#[test]
fn the_limit_pauses_the_recording_once() {
    let mut m = recording_at(59.9);
    assert_eq!(m.handle(Elapsed(60.)), [End]);
    assert!(m.handle(Elapsed(60.1)).is_empty());
    assert_eq!(m.handle(Ended(60.)), [Publish(Phase::Paused)]);
    assert!(m.handle(Resume("b")).is_empty());
    assert_eq!(m.handle(Stop).into_iter().rev().take(2).collect::<Vec<_>>(), [CloseCapture, Publish(Phase::Finished)]);
    assert_eq!(m.result().unwrap().seconds, 60.);
}

#[test]
fn the_limit_counts_every_segment() {
    let mut m = recording_at(40.);
    run(&mut m, [Pause, Ended(40.), Resume("b"), Prepared]);
    assert!(m.handle(Elapsed(19.)).is_empty());
    assert_eq!(m.handle(Elapsed(20.)), [End]);
}

#[test]
fn cancel_releases_the_capture_in_every_phase() {
    let phases = [
        vec![],
        vec![Start],
        vec![Start, Ready],
        vec![Start, Ready, Prepared, Elapsed(2.)],
        vec![Start, Ready, Prepared, Elapsed(2.), Pause],
        vec![Start, Ready, Prepared, Elapsed(2.), Pause, Ended(2.)],
        vec![Start, Ready, Prepared, Elapsed(2.), Stop],
    ];
    for events in phases {
        let mut m = Machine::new("a");
        run(&mut m, events);
        assert_eq!(m.handle(Cancel), [Publish(Phase::Stopped), AbandonJoin, CloseCapture]);
        assert!(run(&mut m, [Ready, Prepared, Ended(2.)]).is_empty());
        assert_eq!(m.phase(), Phase::Stopped);
        assert!(m.result().is_none());
    }
}

#[test]
fn a_recording_under_half_a_second_is_dropped() {
    let mut m = recording_at(0.4);
    assert_eq!(m.handle(Stop), [Publish(Phase::Stopping), Publish(Phase::Stopped), AbandonJoin, CloseCapture]);
    let mut late = recording_at(0.6);
    run(&mut late, [Stop]);
    assert_eq!(late.handle(Ended(0.3)).first(), Some(&Publish(Phase::Stopped)));
}

#[test]
fn a_refused_permission_fails_the_start() {
    let mut m = Machine::new("a");
    run(&mut m, [Start]);
    assert_eq!(m.handle(Failure), [Publish(Phase::Failed), AbandonJoin, CloseCapture]);
    assert!(run(&mut m, [Ready, Stop, Cancel]).is_empty());
}

#[test]
fn an_unplugged_camera_keeps_what_was_recorded() {
    let mut m = full_recording();
    assert_eq!(m.handle(DeviceLost), [End]);
    assert_eq!(m.handle(Ended(3.)), [Publish(Phase::Paused), CloseCapture]);
    assert!(m.handle(Resume("b")).is_empty());
    assert_eq!(m.handle(Stop).into_iter().rev().take(2).collect::<Vec<_>>(), [CloseCapture, Publish(Phase::Finished)]);
    let mut starting = Machine::new("a");
    run(&mut starting, [Start]);
    assert_eq!(starting.handle(DeviceLost).first(), Some(&Publish(Phase::Failed)));
}

#[test]
fn a_restored_take_opens_the_camera_only_to_go_on() {
    for (seconds, phase) in [(0., Phase::Idle), (f64::NAN, Phase::Idle), (3., Phase::Paused), (60., Phase::Paused)] {
        let mut m = Machine::new("a");
        run(&mut m, [Restore(vec![take("a", seconds)])]);
        assert_eq!(m.phase(), phase);
        assert_eq!(
            m.handle(Resume("b")),
            if seconds == 3. { vec![AbandonJoin, Publish(Phase::Starting), OpenCapture] } else { vec![] }
        );
    }
    let resumed = |m: &mut Machine| {
        run(m, [Restore(vec![take("a", 3.)]), Resume("b")]);
    };
    for event in [0, 1, 2, 3] {
        let mut m = Machine::new("a");
        resumed(&mut m);
        let expected = match event {
            0 => vec![Publish(Phase::Paused)],
            3 => vec![Publish(Phase::Stopping), Publish(Phase::Finished)],
            _ => vec![Publish(Phase::Paused)],
        };
        let actual = match event {
            0 => m.handle(Pause),
            1 => m.handle(DeviceLost),
            2 => m.handle(Failure),
            _ => m.handle(Stop),
        };
        let mut expected = expected;
        if event != 0 {
            expected.push(CloseCapture);
        }
        assert_eq!(actual, expected);
        assert_eq!(m.result(), Some(&take("a", 3.)));
        if event == 0 {
            assert_eq!(run(&mut m, [Resume("b"), Pause]), [Publish(Phase::Paused)]);
        }
        assert!(m.handle(Ready).is_empty());
        assert_eq!(
            m.handle(Resume("b")),
            if event == 0 { vec![AbandonJoin, Publish(Phase::Recording), Begin("b".into())] } else { vec![] }
        );
    }
    let mut m = Machine::new("a");
    resumed(&mut m);
    assert_eq!(m.handle(Ready), [Publish(Phase::Recording), Begin("b".into())]);
    assert_eq!(
        run(&mut m, [Prepared, Elapsed(2.), Pause, Ended(2.)]),
        [Join { id: 1, paths: vec!["a".into(), "b".into()], range: None, path: "a.joined0.mp4".into() }]
    );
    assert_eq!([m.segments().len(), if m.is_ending() { 1 } else { 0 }], [2, 0]);
    let mut sent = Machine::new("a");
    run(&mut sent, [Restore(vec![take("a", 3.)]), Resume("b"), Ready, Prepared, Elapsed(2.), Stop]);
    assert!(sent.is_ending());
    assert_eq!(
        sent.handle(Ended(2.)),
        [Join { id: 1, paths: vec!["a".into(), "b".into()], range: None, path: "a.joined0.mp4".into() }]
    );
    assert!(!sent.is_ending());
    let mut parts = Machine::new("a");
    assert_eq!(
        parts.handle(Restore(m.segments().to_vec())),
        [Join { id: 1, paths: vec!["a".into(), "b".into()], range: None, path: "a.joined0.mp4".into() }]
    );
    assert!(parts.handle(Start).is_empty());
    assert_eq!(parts.phase(), Phase::Pausing);
    let mut failed = Machine::new("a");
    failed.handle(Restore(m.segments().to_vec()));
    assert_eq!(failed.handle(Joined(1, None)).first(), Some(&Publish(Phase::Failed)));
    assert!(failed.result().is_none());
    assert_eq!(parts.handle(Joined(1, Some(take("j", 5.)))), [Publish(Phase::Paused)]);
}

#[test]
fn a_write_error_fails_the_recording() {
    for events in [vec![], vec![Stop], vec![Pause]] {
        let mut m = full_recording();
        run(&mut m, events);
        assert_eq!(
            m.handle(Failure),
            [Publish(Phase::Failed), AbandonJoin, CloseCapture, NotStored { seconds: None, sent: false }]
        );
        assert!(m.handle(Ended(3.)).is_empty());
    }
    let mut m = full_recording();
    run(&mut m, [Pause, Ended(3.), Resume("b"), Prepared, Elapsed(1.), Stop, Ended(1.)]);
    assert_eq!(
        m.handle(Joined(1, None)),
        [Publish(Phase::Finished), CloseCapture, NotStored { seconds: Some(3.), sent: true }]
    );
    assert_eq!(m.result(), Some(&take("a", 3.)));
}

#[test]
fn a_trim_replaces_the_recording() {
    let mut m = full_recording();
    run(&mut m, [Pause, Ended(3.)]);
    for range in [-1.0..2.0, 1.0..4.0, 1.0..1.0] {
        assert!(m.handle(Trim(range, "t")).is_empty());
    }
    assert_eq!(
        m.handle(Trim(1.0..2.0, "t")),
        [Join { id: 1, paths: vec!["a".into()], range: Some(1.0..2.0), path: "t".into() }]
    );
    assert!(m.trimming());
    assert!(m.handle(Joined(7, Some(take("t", 1.)))).is_empty());
    assert_eq!(m.handle(Joined(1, Some(take("t", 1.)))), [Publish(Phase::Paused)]);
    assert_eq!(m.completed(), 1.);
    assert!(!m.original_take());
    assert_eq!(m.handle(Trim(0.0..1.0, "u")).len(), 1);
    assert!(m.handle(Joined(2, None)).is_empty());
    assert_eq!(m.result().unwrap().path, "t");
}

fn recording_at(seconds: f64) -> Machine {
    let mut m = recording();
    m.handle(Prepared);
    m.handle(Elapsed(seconds));
    m
}

fn recording_after(segments: &[f64]) -> Machine {
    let mut m = Machine::new("0");
    run(&mut m, [Start, Ready, Prepared]);
    for (index, seconds) in segments.iter().copied().enumerate() {
        run(&mut m, [Elapsed(seconds), Pause, Ended(seconds)]);
        if index > 0 {
            m.handle(Joined(index as i64, Some(take("joined", m.completed()))));
        }
        let path = (index + 1).to_string();
        m.handle(Resume(&path));
        m.handle(Prepared);
    }
    m.handle(Elapsed(2.));
    m
}

#[test]
fn a_write_error_after_a_pause_keeps_the_finished_segment() {
    for events in [vec![], vec![Pause]] {
        let mut m = recording_after(&[3.]);
        run(&mut m, events);
        assert_eq!(
            m.handle(Failure),
            [Publish(Phase::Paused), CloseCapture, NotStored { seconds: Some(3.), sent: false }]
        );
        assert_eq!(m.result(), Some(&take("0", 3.)));
        assert_eq!(m.total(), 3.);
        assert!(run(&mut m, [Failure, Ended(2.), Resume("2")]).is_empty());
        assert_eq!(m.handle(Stop), [Publish(Phase::Stopping), AbandonJoin, Publish(Phase::Finished), CloseCapture]);
        assert_eq!(m.result(), Some(&take("0", 3.)));
    }
}

#[test]
fn a_write_error_while_sending_sends_the_finished_segment_and_says_so() {
    let mut m = recording_after(&[3.]);
    run(&mut m, [Stop]);
    assert_eq!(
        m.handle(Failure),
        [Publish(Phase::Finished), CloseCapture, NotStored { seconds: Some(3.), sent: true }]
    );
    assert_eq!(m.result(), Some(&take("0", 3.)));
}

#[test]
fn a_write_error_joins_every_finished_segment() {
    let mut m = recording_after(&[3., 4.]);
    assert_eq!(
        m.handle(Failure),
        [Join { id: 2, paths: vec!["0".into(), "1".into()], range: None, path: "0.joined1.mp4".into() }]
    );
    assert_eq!(m.phase(), Phase::Pausing);
    let mut paused = m;
    assert_eq!(
        paused.handle(Joined(2, Some(take("j", 7.)))),
        [Publish(Phase::Paused), CloseCapture, NotStored { seconds: Some(7.), sent: false }]
    );
    assert_eq!(paused.result(), Some(&take("j", 7.)));
    let mut stopped = recording_after(&[3., 4.]);
    let mut failed = recording_after(&[3., 4.]);
    run(&mut stopped, [Stop]);
    assert_eq!(
        stopped.handle(Failure),
        [Join { id: 2, paths: vec!["0".into(), "1".into()], range: None, path: "0.joined1.mp4".into() }]
    );
    assert_eq!(
        run(&mut stopped, [Joined(2, Some(take("j", 7.)))]),
        [Publish(Phase::Finished), CloseCapture, NotStored { seconds: Some(7.), sent: true }]
    );
    assert_eq!(
        failed.handle(Failure),
        [Join { id: 2, paths: vec!["0".into(), "1".into()], range: None, path: "0.joined1.mp4".into() }]
    );
    assert_eq!(
        failed.handle(Joined(2, None)),
        [Publish(Phase::Paused), CloseCapture, NotStored { seconds: Some(4.), sent: false }]
    );
    assert_eq!(failed.result(), Some(&take("1", 4.)));
}

#[test]
fn an_end_that_comes_after_the_error_is_ignored() {
    for stopping in [false, true] {
        let mut m = recording_after(&[3., 4.]);
        assert_eq!(run(&mut m, [if stopping { Stop } else { Pause }]).last(), Some(&End));
        assert_eq!(
            m.handle(Failure),
            [Join { id: 2, paths: vec!["0".into(), "1".into()], range: None, path: "0.joined1.mp4".into() }]
        );
        assert!(m.handle(Ended(2.)).is_empty());
        assert_eq!(m.total(), 7.);
        assert_eq!(
            m.handle(Joined(2, Some(take("j", 7.)))).last(),
            Some(&NotStored { seconds: Some(7.), sent: stopping })
        );
    }
}

#[test]
fn a_failed_join_keeps_the_longest_segment() {
    for (segments, kept) in [(&[3., 50.][..], 1), (&[4., 3.][..], 0), (&[3., 3.][..], 0), (&[0.2, 4.][..], 1)] {
        let mut m = recording_after(segments);
        run(&mut m, [Pause, Ended(2.)]);
        let expected = take(&kept.to_string(), segments[kept]);
        assert_eq!(
            m.handle(Joined(2, None)),
            [Publish(Phase::Paused), NotStored { seconds: Some(expected.seconds), sent: false }]
        );
        assert_eq!(m.result(), Some(&expected));
        assert_eq!(m.total(), expected.seconds);
        assert_eq!(m.handle(Resume("next")), [AbandonJoin, Publish(Phase::Recording), Begin("next".into())]);
    }
    let mut full = recording_after(&[40.]);
    run(&mut full, [Elapsed(20.), Ended(20.), Joined(1, None)]);
    assert_eq!(full.handle(Resume("next")).last(), Some(&Begin("next".into())));
    let mut short = recording_after(&[0.3]);
    assert_eq!(
        run(&mut short, [Pause, Ended(0.3), Joined(1, None)]),
        [Publish(Phase::Failed), AbandonJoin, CloseCapture, NotStored { seconds: None, sent: false }]
    );
}

#[test]
fn a_recording_with_nothing_to_send_is_lost_aloud() {
    for (segments, events) in [
        (&[][..], vec![]),
        (&[][..], vec![Stop]),
        (&[][..], vec![Pause]),
        (&[0.3][..], vec![]),
        (&[0.3][..], vec![Stop]),
    ] {
        let mut m = recording_after(segments);
        run(&mut m, events);
        assert_eq!(
            m.handle(Failure),
            [Publish(Phase::Failed), AbandonJoin, CloseCapture, NotStored { seconds: None, sent: false }]
        );
        assert!(m.result().is_none());
    }
}

#[test]
fn an_error_without_an_open_file_loses_nothing() {
    let mut paused = recording_after(&[3.]);
    run(&mut paused, [Pause, Ended(2.)]);
    let mut joining = recording_after(&[3.]);
    run(&mut joining, [Pause, Ended(2.)]);
    paused.handle(Joined(1, Some(take("j", 5.))));
    assert_eq!(paused.handle(Failure), [CloseCapture]);
    assert_eq!(paused.result(), Some(&take("j", 5.)));
    assert!(joining.handle(Failure).is_empty());
    assert_eq!(joining.handle(Joined(1, Some(take("j", 5.)))), [Publish(Phase::Paused), CloseCapture]);
}

struct Steps {
    state: u64,
}

impl Steps {
    fn new(state: u64) -> Self {
        Self { state }
    }

    fn next(&mut self, count: u64) -> usize {
        self.state = self.state.wrapping_mul(6_364_136_223_846_793_005).wrapping_add(1_442_695_040_888_963_407);
        (self.state >> 33) as usize % count as usize
    }
}

enum LossReply {
    Prepared,
    Ended(f64),
    Joined(i64, Option<Take>),
}

struct LossRecorder {
    machine: Machine,
    replies: Vec<LossReply>,
    notices: Vec<Option<f64>>,
    whole: Vec<f64>,
    unsaid: bool,
    writing: bool,
}

impl LossRecorder {
    fn new() -> Self {
        Self {
            machine: Machine::new("0"),
            replies: Vec::new(),
            notices: Vec::new(),
            whole: Vec::new(),
            unsaid: false,
            writing: false,
        }
    }

    fn send(&mut self, event: Event<'_>, steps: &mut Steps) {
        if matches!(event, Failure) && self.writing {
            self.unsaid = true;
            self.writing = false;
            self.replies.clear();
        }
        if let Ended(seconds) = event {
            self.writing = false;
            self.whole.push(seconds);
        }
        if matches!(event, Joined(_, None)) {
            self.unsaid = true;
        }
        for effect in self.machine.handle(event) {
            match effect {
                Begin(_) => {
                    self.writing = true;
                    self.replies.push(LossReply::Prepared);
                }
                End => {
                    let seconds = [0.2, 3., 10.][steps.next(3)];
                    self.replies.push(LossReply::Ended(seconds));
                }
                Join { id, path, .. } => {
                    let take = if steps.next(3) == 0 { None } else { Some(take(&path, self.machine.completed())) };
                    self.replies.push(LossReply::Joined(id, take));
                }
                NotStored { seconds, .. } => {
                    assert!(self.unsaid);
                    self.unsaid = false;
                    self.notices.push(seconds);
                }
                _ => {}
            }
        }
    }

    fn reply(&mut self, steps: &mut Steps) {
        if let Some(reply) = self.replies.first() {
            let reply = match reply {
                LossReply::Prepared => LossReply::Prepared,
                LossReply::Ended(seconds) => LossReply::Ended(*seconds),
                LossReply::Joined(id, take) => LossReply::Joined(*id, take.clone()),
            };
            self.replies.remove(0);
            match reply {
                LossReply::Prepared => self.send(Prepared, steps),
                LossReply::Ended(seconds) => self.send(Ended(seconds), steps),
                LossReply::Joined(id, take) => self.send(Joined(id, take), steps),
            }
        }
    }
}

#[test]
fn every_loss_is_said_once_and_keeps_what_is_whole() {
    let mut endings = std::collections::HashMap::<String, usize>::new();
    let mut steps = Steps::new(1);
    for round in 1..=20_000 {
        let mut recorder = LossRecorder::new();
        recorder.send(Start, &mut steps);
        recorder.send(Ready, &mut steps);
        for index in 1..=4 + steps.next(16) {
            match steps.next(8) {
                0..=2 => recorder.reply(&mut steps),
                3 => recorder.send(Elapsed(3.), &mut steps),
                4 => recorder.send(Pause, &mut steps),
                5 | 6 => {
                    let path = index.to_string();
                    recorder.send(Resume(&path), &mut steps);
                }
                _ if steps.next(3) == 0 => recorder.send(Failure, &mut steps),
                _ => {}
            }
        }
        recorder.send(Elapsed(3.), &mut steps);
        recorder.send(Stop, &mut steps);
        for _ in 0..8 {
            recorder.reply(&mut steps);
        }
        assert!(!recorder.unsaid, "round {round}");
        assert_eq!(recorder.machine.phase() == Phase::Failed, recorder.notices.last() == Some(&None), "round {round}");
        if recorder.machine.phase() == Phase::Failed {
            assert!(
                !recorder.whole.iter().any(|seconds| *seconds >= telegram_video_message::SHORTEST),
                "round {round}"
            );
        }
        *endings.entry(format!("{:?}, {}", recorder.machine.phase(), !recorder.notices.is_empty())).or_default() += 1;
    }
    for ending in ["Finished, false", "Finished, true", "Failed, true"] {
        assert!(endings.get(ending).copied().unwrap_or_default() > 500, "{ending}");
    }
}

enum SequenceReply {
    Ready,
    Prepared,
    Ended(f64),
    Joined(i64, Option<Take>),
}

struct SequenceRecorder {
    machine: Machine,
    replies: Vec<SequenceReply>,
    removed: std::collections::HashSet<String>,
    opened: usize,
    closed: usize,
    writing: bool,
    prepared: bool,
    seconds: f64,
    fails_join: bool,
    problems: Vec<String>,
}

impl SequenceRecorder {
    fn new() -> Self {
        Self {
            machine: Machine::new("original"),
            replies: Vec::new(),
            removed: std::collections::HashSet::new(),
            opened: 0,
            closed: 0,
            writing: false,
            prepared: false,
            seconds: 0.,
            fails_join: false,
            problems: Vec::new(),
        }
    }

    fn send(&mut self, event: Event<'_>) {
        for effect in self.machine.handle(event) {
            match effect {
                OpenCapture => {
                    self.opened += 1;
                    self.replies.push(SequenceReply::Ready);
                }
                CloseCapture => self.closed += 1,
                Begin(path) => {
                    if self.writing {
                        self.problems.push("two files at once".into());
                    }
                    if self.removed.contains(&path) {
                        self.problems.push("a removed file is written again".into());
                    }
                    self.writing = true;
                    self.prepared = false;
                    self.seconds = 0.;
                    self.replies.push(SequenceReply::Prepared);
                }
                End => {
                    if !self.writing || !self.prepared {
                        self.problems.push("the end of a file that isn't written".into());
                    }
                    self.replies.push(SequenceReply::Ended(self.seconds));
                }
                Join { id, paths, path, .. } => {
                    if paths.iter().any(|path| self.removed.contains(path)) {
                        self.problems.push("a removed file is joined".into());
                    }
                    let joined = if self.fails_join {
                        None
                    } else {
                        Some(take(&path, telegram_video_message::SHORTEST.max(self.machine.total())))
                    };
                    self.replies.push(SequenceReply::Joined(id, joined));
                }
                Remove(paths) => self.removed.extend(paths),
                AbandonJoin | Publish(_) | NotStored { .. } => {}
            }
        }
        if let Some(result) = self.machine.result() {
            if self.removed.contains(&result.path) {
                self.problems.push("the result was removed".into());
            }
        }
        if matches!(self.machine.phase(), Phase::Paused | Phase::Finished) && self.machine.result().is_none() {
            self.problems.push(format!("{:?} without a result", self.machine.phase()));
        }
    }

    fn reply(&mut self) {
        if self.replies.is_empty() {
            return;
        }
        let reply = match &self.replies[0] {
            SequenceReply::Ready => SequenceReply::Ready,
            SequenceReply::Prepared => SequenceReply::Prepared,
            SequenceReply::Ended(seconds) => SequenceReply::Ended(*seconds),
            SequenceReply::Joined(id, take) => SequenceReply::Joined(*id, take.clone()),
        };
        self.replies.remove(0);
        match reply {
            SequenceReply::Ready => self.send(Ready),
            SequenceReply::Prepared => {
                self.prepared = true;
                self.send(Prepared)
            }
            SequenceReply::Ended(seconds) => {
                self.writing = false;
                self.send(Ended(seconds))
            }
            SequenceReply::Joined(id, take) => self.send(Joined(id, take)),
        }
    }
}

#[test]
fn every_sequence_ends_and_keeps_its_files() {
    let mut endings = std::collections::HashMap::<String, usize>::new();
    for seed in 1..=40_000 {
        let is_restored = seed > 20_000;
        let mut steps = Steps::new(seed);
        let mut recorder = SequenceRecorder::new();
        recorder.fails_join = steps.next(8) == 0;
        if !is_restored {
            recorder.send(Start);
        } else if steps.next(2) == 0 {
            recorder.send(Restore(vec![take("original", 3.)]));
        } else {
            recorder.send(Restore(vec![take("original", 3.), take("part", 2.)]));
        }
        recorder.reply();
        let mut log = Vec::new();
        for index in 0..3 + steps.next(12) {
            let step = steps.next(24);
            log.push(step);
            match step {
                0..=7 => recorder.reply(),
                8..=12 if recorder.prepared && recorder.writing => {
                    recorder.seconds = [0.1, 0.4, 2., 30., 60.][steps.next(5)];
                    recorder.send(Elapsed(recorder.seconds));
                }
                13..=15 => recorder.send(Pause),
                16..=18 => {
                    let path = format!("resumed{index}");
                    recorder.send(Resume(&path));
                }
                19..=21 => {
                    let end = recorder.machine.result().map_or(1., |result| result.seconds) / 2.;
                    let path = format!("trimmed{index}");
                    recorder.send(Trim(0. ..end, &path));
                }
                22 => recorder.send(DeviceLost),
                23 if steps.next(4) == 0 => recorder.send(Cancel),
                _ => {}
            }
        }
        recorder.send(Stop);
        for _ in 0..8 {
            recorder.reply();
        }
        assert!(
            recorder.problems.is_empty(),
            "seed {seed}: {log:?} {:?} phase {:?} replies {} writing {} prepared {}",
            recorder.problems,
            recorder.machine.phase(),
            recorder.replies.len(),
            recorder.writing,
            recorder.prepared
        );
        assert!(
            matches!(recorder.machine.phase(), Phase::Finished | Phase::Stopped | Phase::Failed),
            "seed {seed} stays {:?}: {log:?}",
            recorder.machine.phase()
        );
        assert!(recorder.opened == 1 || (is_restored && recorder.opened == 0));
        assert!(recorder.closed > 0, "seed {seed} keeps the camera: {log:?}");
        *endings.entry(format!("{:?}", recorder.machine.phase())).or_default() += 1;
    }
    for phase in [Phase::Finished, Phase::Stopped, Phase::Failed] {
        assert!(endings.get(&format!("{:?}", phase)).copied().unwrap_or_default() > 500, "{phase:?}");
    }
}
