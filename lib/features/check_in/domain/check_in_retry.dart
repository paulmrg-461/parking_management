/// How long submitting the same data again is a retry of the same entry. Any
/// later it may be the same car coming back, and replaying the first entry
/// would leave the new visit unregistered.
const checkInRetryWindow = Duration(minutes: 10);
