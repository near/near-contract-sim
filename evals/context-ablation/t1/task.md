A user reports a bug in this repository's explore API:

> I declare `must_not_fail("on_keep")` on a harness whose op calls `put`
> on `batch.near`, which makes one receipt batching two function calls,
> `on_keep` and `noop`. A curves run finds the gas margin at
> `batch.near::on_keep,noop (Put)`, as the summary shows. But
> `audit.found_at("gas margin", "batch.near::on_keep")` returns `None`.
> Since `must_not_fail` accepted the one method, I expected `found_at` to
> find that receipt's finding by the same call.

Fix it. When you're done, commit your work on the current branch: the
commit message's first line is the pull request title you'd use. Work
autonomously and don't ask questions.
