/// Client-side facet for the plans list (user flows §3: a Free / Premium-
/// badged catalog grid, plus the user's own custom plans). Applied over the
/// live drift stream in `WorkoutPlansBloc`; extend with more facets (level,
/// goal, search) as the screen grows.
enum PlanFilter {
  /// Everything the user can currently see: catalog free plans, any entitled
  /// premium plans that have been pulled into drift, and custom plans.
  all,

  /// Free catalog plans only.
  free,

  /// Premium-badged plans only.
  premium,

  /// The user's own custom-built plans.
  custom,
}
