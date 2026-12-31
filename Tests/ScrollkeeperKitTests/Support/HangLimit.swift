import Testing

extension Trait where Self == TimeLimitTrait {
    /// Stops a test that hangs. All tests start at once, and those on the main thread wait there for the window tests
    /// too (`NewListTests`): on a slow Mac that alone took over a minute, so a shorter limit would measure the Mac.
    static var hangLimit: Self { .timeLimit(.minutes(5)) }
}
