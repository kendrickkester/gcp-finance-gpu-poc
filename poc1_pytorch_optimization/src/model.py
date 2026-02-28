import torch
import torch.nn as nn

class MLP(nn.Module):
    """Simple, intentionally heavy MLP for GPU profiling and optimization."""
    def __init__(self, in_dim: int = 256, hidden_dim: int = 2048, layers: int = 6, out_dim: int = 2):
        super().__init__()
        mods = [nn.Linear(in_dim, hidden_dim), nn.GELU()]
        for _ in range(layers - 2):
            mods += [nn.Linear(hidden_dim, hidden_dim), nn.GELU()]
        mods += [nn.Linear(hidden_dim, out_dim)]
        self.net = nn.Sequential(*mods)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return self.net(x)