package mcfabik.corescada.block;

import mcfabik.corescada.blockentity.SlantedConsoleBlockEntity;
import mcfabik.corescada.client.ConsoleConfigScreen;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.network.chat.Component;
import net.minecraft.server.level.ServerPlayer;
import net.minecraft.world.InteractionResult;
import net.minecraft.world.entity.player.Player;
import net.minecraft.world.item.context.BlockPlaceContext;
import net.minecraft.world.level.BlockGetter;
import net.minecraft.world.level.Level;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.EntityBlock;
import net.minecraft.world.level.block.HorizontalDirectionalBlock;
import net.minecraft.world.level.block.SlabBlock;
import net.minecraft.world.level.block.entity.BlockEntity;
import net.minecraft.world.level.block.state.BlockState;
import net.minecraft.world.level.block.state.StateDefinition;
import net.minecraft.world.level.block.state.properties.DirectionProperty;
import net.minecraft.world.level.block.state.properties.SlabType;
import net.minecraft.world.phys.BlockHitResult;
import net.minecraft.world.phys.shapes.CollisionContext;
import net.minecraft.world.phys.shapes.Shapes;
import net.minecraft.world.phys.shapes.VoxelShape;
import org.jetbrains.annotations.Nullable;

import java.util.EnumMap;
import java.util.Map;

public class SlantedConsoleSlabBlock extends SlabBlock implements EntityBlock {
    public static final DirectionProperty FACING = HorizontalDirectionalBlock.FACING;

    private static final Map<Direction, VoxelShape> BOTTOM_SHAPES = buildRotatedShapes(
            Shapes.or(
                    Block.box(0.0, 0.0, 0.0, 16.0, 3.5, 16.0),
                    Block.box(0.0, 3.5, 5.0, 16.0, 6.5, 16.0),
                    Block.box(0.0, 6.5, 10.5, 16.0, 9.5, 16.0)
            )
    );

    private static final Map<Direction, VoxelShape> TOP_SHAPES = buildRotatedShapes(
            Shapes.or(
                    Block.box(0.0, 8.0, 0.0, 16.0, 12.0, 16.0),
                    Block.box(0.0, 12.0, 5.0, 16.0, 14.0, 16.0),
                    Block.box(0.0, 14.0, 11.0, 16.0, 16.0, 16.0)
            )
    );

    private static final Map<Direction, VoxelShape> DOUBLE_SHAPES = buildRotatedShapes(
            Shapes.or(
                    Block.box(0.0, 0.0, 0.0, 16.0, 12.0, 16.0),
                    Block.box(0.0, 12.0, 5.0, 16.0, 14.0, 16.0),
                    Block.box(0.0, 14.0, 11.0, 16.0, 16.0, 16.0)
            )
    );

    public SlantedConsoleSlabBlock(Properties properties) {
        super(properties);
        this.registerDefaultState(this.stateDefinition.any()
                .setValue(FACING, Direction.NORTH)
                .setValue(TYPE, SlabType.BOTTOM)
                .setValue(WATERLOGGED, false));
    }

    @Override
    protected void createBlockStateDefinition(StateDefinition.Builder<Block, BlockState> builder) {
        super.createBlockStateDefinition(builder);
        builder.add(FACING);
    }

    @Override
    protected VoxelShape getShape(BlockState state, BlockGetter level, BlockPos pos, CollisionContext context) {
        Direction facing = state.getValue(FACING);
        return switch (state.getValue(TYPE)) {
            case TOP -> TOP_SHAPES.get(facing);
            case DOUBLE -> DOUBLE_SHAPES.get(facing);
            case BOTTOM -> BOTTOM_SHAPES.get(facing);
        };
    }

    private static Map<Direction, VoxelShape> buildRotatedShapes(VoxelShape northShape) {
        Map<Direction, VoxelShape> map = new EnumMap<>(Direction.class);
        for (Direction dir : Direction.Plane.HORIZONTAL) {
            map.put(dir, rotateShape(Direction.NORTH, dir, northShape));
        }
        return map;
    }

    private static VoxelShape rotateShape(Direction from, Direction to, VoxelShape shape) {
        VoxelShape[] buffer = new VoxelShape[]{shape, Shapes.empty()};
        int times = (to.get2DDataValue() - from.get2DDataValue() + 4) % 4;
        for (int i = 0; i < times; i++) {
            buffer[0].forAllBoxes((minX, minY, minZ, maxX, maxY, maxZ) -> buffer[1] = Shapes.or(
                    buffer[1],
                    Shapes.box(1.0 - maxZ, minY, minX, 1.0 - minZ, maxY, maxX)
            ));
            buffer[0] = buffer[1];
            buffer[1] = Shapes.empty();
        }
        return buffer[0];
    }

    @Override
    public BlockState getStateForPlacement(BlockPlaceContext context) {
        BlockPos pos = context.getClickedPos();
        BlockState existing = context.getLevel().getBlockState(pos);
        if (existing.is(this)) {
            return existing.setValue(TYPE, SlabType.DOUBLE).setValue(WATERLOGGED, false);
        }

        BlockState base = super.getStateForPlacement(context);
        if (base == null) {
            base = this.defaultBlockState();
        }
        return base.setValue(FACING, context.getHorizontalDirection().getOpposite());
    }

    @Override
    protected InteractionResult useWithoutItem(BlockState state, Level level, BlockPos pos, Player player, BlockHitResult hitResult) {
        if (player.isShiftKeyDown()) {
            if (level.isClientSide) {
                int currentId = -1;
                if (level.getBlockEntity(pos) instanceof SlantedConsoleBlockEntity consoleBe) {
                    currentId = consoleBe.getTargetComputerId();
                }
                ConsoleConfigScreen.open(pos, currentId);
            }
            return InteractionResult.sidedSuccess(level.isClientSide);
        }

        if (!level.isClientSide && player instanceof ServerPlayer serverPlayer) {
            if (level.getBlockEntity(pos) instanceof SlantedConsoleBlockEntity consoleBe) {
                if (consoleBe.getTargetComputerId() < 0) {
                    serverPlayer.displayClientMessage(
                            Component.translatable("message.corescada.no_target_computer"),
                            true
                    );
                    return InteractionResult.CONSUME;
                }
                consoleBe.openLinkedTerminal(serverPlayer);
                return InteractionResult.CONSUME;
            }
        }

        return InteractionResult.sidedSuccess(level.isClientSide);
    }

    @Nullable
    @Override
    public BlockEntity newBlockEntity(BlockPos pos, BlockState state) {
        return new SlantedConsoleBlockEntity(pos, state);
    }
}