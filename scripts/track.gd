class_name Track
extends RefCounted

## Shared track geometry. Both the train and the obstacle spawner read lane
## positions from here so they can never drift out of sync.

const LANE_X: Array[float] = [-3.0, 0.0, 3.0]
const LANE_COUNT: int = 3
