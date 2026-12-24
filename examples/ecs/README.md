# ECS

Small programs about worlds, systems, and lists.
Most print what happens; two draw it.

```
just example ecs                                  # list them
just example ecs message                          # run one
just example ecs hierarchy                        # open a window
just example ecs hierarchy picture 60 out.png     # draw 60 frames and save the last
```

Start with `ecs_guide`.

| Example                         | What it shows                                                                                               |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `bundles`                       | A struct of components is inserted, spawned, and removed as one                                             |
| `family`                        | Children in an order, a value handed down a tree, a tree copied with its references, and a check of parents |
| `recorded_commands`             | Threads record what should happen, and the lists are applied in order                                       |
| `tracing`                       | Which system spawned an entity, and which one changed it                                                    |
| `callbacks`                     | A lever carries a list of acts that can change while the game runs, and a pull starts them                  |
| `change_detection`              | Change marks lead a reader to the few rows that may have changed, and `Dated` keeps the ticks of every row  |
| `component_hooks`               | Hooks keep an index right, whoever adds, changes, or removes a component                                    |
| `contiguous_query`              | A group keeps its pages whole, so a row system runs over plain slices                                       |
| `crowd`                         | Units steer and choose targets on many threads, and their hits come back in order                           |
| `custom_executor`               | A loop of your own over the entries of a list counts and skips systems                                      |
| `system_param`                  | A system asks for one struct of views instead of many columns                                               |
| `custom_schedule`               | A second list runs when the game wants it to                                                                |
| `delayed_commands`              | Acts with a due time happen later, once or again and again                                                  |
| `dynamic`                       | Values under names hold what only a script knows, and are saved with the world                              |
| `ecs_guide`                     | The whole ECS in one small bakery: worlds, systems, lists, events, and a plugin                             |
| `entity_disabling`              | Families fall asleep far from the player, and systems leave them out                                        |
| `error_handling`                | Functions and whole systems fail with typed errors, and other systems decide what to do about them          |
| `extraction`                    | A renderer copies only what changed out of the world                                                        |
| `fallible_params`               | A system returns early when an optional resource or the one entity is missing                               |
| `fixed_timestep`                | Ticks of one length run inside frames of any length                                                         |
| `generic_system`                | One generic function over a column serves many components, and a row system takes any of two                |
| `generic_plugin`                | One plugin world with a type parameter serves two kinds of things                                           |
| `hierarchy`                     | Children follow their parent, and go when it goes                                                           |
| `hotpatching_systems`           | Edit a system while the program runs, and the world lives on under the new code                             |
| `immutable_components`          | Private fields leave one function that can write a component and its index                                  |
| `iter_combinations`             | Every pair of bodies pulls on each other                                                                    |
| `message`                       | Events reach later systems in the same tick and earlier ones in the next                                    |
| `nondeterministic_system_order` | The list is the order, and mistakes in it can be found                                                      |
| `observer_propagation`          | A hit walks up the tree until something stops it                                                            |
| `observers`                     | Mines carry what they do when pressed, and one sets off the next at once                                    |
| `one_shot_systems`              | A system is a function, so any code can call it                                                             |
| `parallel_query`                | Row systems on many threads read a shared map and give events and totals in the same order                  |
| `relationships`                 | Links, bonds with a value, and what is left when one side goes                                              |
| `removal_detection`             | A watch gives the exact lists of what came and went                                                         |
| `run_conditions`                | A condition over a resource switches systems and whole lists on and off                                     |
| `side_by_side`                  | Systems that share nothing run at the same time, and the world stays the same                               |
| `startup_system`                | A plain function fills the world before the first tick                                                      |
| `state_scoped`                  | Entities and events that belong to a state go, or fall asleep, when it is left                              |
| `system_closure`                | What a system remembers and how it is set up are values in the world                                        |
| `system_piping`                 | The result of one function is the argument of the next                                                      |
| `system_stepping`               | A debugger runs a list one system at a time                                                                 |
