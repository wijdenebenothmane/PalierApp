using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261229194740_Cardio : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "cardio_entries",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                date = table.Column<DateOnly>(type: "date", nullable: false),
                machine = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: false),
                note = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                plan_cardio_id = table.Column<Guid>(type: "uuid", nullable: true),
                effort_cadence = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_distance_km = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_floors = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_heart_rate = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_incline_percent = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_kcal = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_level = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_minutes = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                effort_speed_kmh = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_watts = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_cardio_entries", x => x.id);
                table.ForeignKey(
                    name: "fk_cardio_entries_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "plan_cardio",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                plan_day_id = table.Column<Guid>(type: "uuid", nullable: false),
                machine = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: false),
                position = table.Column<int>(type: "integer", nullable: false),
                from = table.Column<DateOnly>(type: "date", nullable: false),
                until = table.Column<DateOnly>(type: "date", nullable: true),
                effort_cadence = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_distance_km = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_floors = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_heart_rate = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_incline_percent = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_kcal = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_level = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_minutes = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                effort_speed_kmh = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                effort_watts = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_plan_cardio", x => x.id);
                table.ForeignKey(
                    name: "fk_plan_cardio_plan_days_plan_day_id",
                    column: x => x.plan_day_id,
                    principalSchema: "palier",
                    principalTable: "plan_days",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_cardio_entries_user_id_date",
            schema: "palier",
            table: "cardio_entries",
            columns: new[] { "user_id", "date" });

        migrationBuilder.CreateIndex(
            name: "ix_plan_cardio_plan_day_id",
            schema: "palier",
            table: "plan_cardio",
            column: "plan_day_id");
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "cardio_entries",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "plan_cardio",
            schema: "palier");
    }
}
